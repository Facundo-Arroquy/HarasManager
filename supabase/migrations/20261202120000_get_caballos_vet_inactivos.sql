-- "Dados de baja" del panel del vet: sumar los caballos de empresa.
--
-- `get_caballos_propios_vet_inactivos()` solo devuelve los caballos PROPIOS del
-- vet (`vet_owner_id = uid AND sociedad_id IS NULL`). Un caballo de una empresa
-- a la que el vet accede (por `acceso_vet` o `acceso_vet_sociedad`) que se da
-- de baja desaparece de todos lados: `get_caballos_veterinario()` filtra
-- `activo = true` y esta lista no lo incluye. `reactivar_caballos_veterinario`
-- ya acepta esos caballos (valida `vet_tiene_acceso`), pero no había pantalla
-- desde donde elegirlos.
--
-- Función nueva en vez de reemplazar la anterior: cambia el tipo de retorno
-- (columnas `sociedad_id`, `empresa_nombre`, `propio`), y el frontend en
-- producción sigue llamando a la vieja hasta que se despliegue este cambio.
-- La vieja se puede dropear en una migración posterior.

CREATE OR REPLACE FUNCTION public.get_caballos_vet_inactivos()
RETURNS TABLE(
  id               UUID,
  nombre           TEXT,
  categoria        TEXT,
  fecha_nacimiento DATE,
  raza_nombre      TEXT,
  pelaje_nombre    TEXT,
  fecha_baja       TIMESTAMPTZ,
  consultas        INTEGER,
  sociedad_id      UUID,
  empresa_nombre   TEXT,
  -- true → cuenta para el cupo del plan (propio del vet y sin empresa)
  propio           BOOLEAN
)
LANGUAGE sql
STABLE SECURITY DEFINER
SET search_path TO 'public'
AS $function$
  SELECT
    c.id,
    c.nombre::TEXT,
    c.categoria::TEXT,
    c.fecha_nacimiento,
    r.nombre::TEXT   AS raza_nombre,
    pel.nombre::TEXT AS pelaje_nombre,
    c.updated_at     AS fecha_baja,
    COALESCE(h.total, 0)::INTEGER AS consultas,
    c.sociedad_id,
    s.nombre::TEXT   AS empresa_nombre,
    (c.vet_owner_id = auth.uid() AND c.sociedad_id IS NULL) AS propio
  FROM caballo c
  LEFT JOIN sociedad   s   ON s.id   = c.sociedad_id
  LEFT JOIN cat_raza   r   ON r.id   = c.raza_id
  LEFT JOIN cat_pelaje pel ON pel.id = c.pelaje_id
  LEFT JOIN LATERAL (
    SELECT COUNT(*) AS total
    FROM historial_clinico hc
    WHERE hc.caballo_id = c.id
      AND hc.anulada_at IS NULL
  ) h ON TRUE
  WHERE c.activo = FALSE
    -- Mismo criterio que `_vet_valida_propios`: lo que se lista es exactamente
    -- lo que `reactivar_caballos_veterinario` acepta.
    AND (
      (c.vet_owner_id = auth.uid() AND c.sociedad_id IS NULL)
      OR vet_tiene_acceso(c.id)
    )
  ORDER BY c.updated_at DESC;
$function$;

REVOKE ALL ON FUNCTION public.get_caballos_vet_inactivos() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_caballos_vet_inactivos() TO authenticated;
