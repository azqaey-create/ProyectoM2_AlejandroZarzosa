--- AVANCE 2

-- Query 1: Monitoreo de Viajes Activos

SELECT 
    trip_id, 
    vehicle_id, 
    driver_id, 
    departure_datetime, 
    status
FROM trips
WHERE status = 'in_progress'
ORDER BY departure_datetime DESC;


-- Query 2: Último mantenimiento por vehículo
explain analyze
SELECT 
    v.vehicle_id, 
    v.license_plate, 
    v.vehicle_type, 
    MAX(m.maintenance_date) AS ultima_fecha_mantenimiento
FROM vehicles v
LEFT JOIN maintenance m ON v.vehicle_id = m.vehicle_id
WHERE v.status = 'active'
GROUP BY v.vehicle_id, v.license_plate, v.vehicle_type
ORDER BY ultima_fecha_mantenimiento DESC
limit 10 

-- Query 3: Resumen de flota y costos de mantenimiento
explain analyze
SELECT 
    COUNT(DISTINCT v.vehicle_id) AS total_unidades,
    ROUND(AVG(v.capacity_kg), 2) AS capacidad_carga_promedio,
    SUM(m.cost) AS inversion_total_mantenimiento
FROM vehicles v
JOIN maintenance m ON v.vehicle_id = m.vehicle_id;

--Query 4: Ver qué conductor lleva qué carga y hacia qué ciudad se dirige.
explain analyze
SELECT 
    t.trip_id, 
    d.first_name, 
    d.last_name, 
    r.origin_city, 
    r.destination_city, 
    t.total_weight_kg
FROM trips t
JOIN drivers d ON t.driver_id = d.driver_id
JOIN routes r ON t.route_id = r.route_id
LIMIT 20;

-- Query 5: Eficiencia de combustible y conductores
explain analyze
SELECT first_name, last_name, employee_code
FROM drivers
WHERE driver_id IN (
    SELECT driver_id 
    FROM trips 
    WHERE fuel_consumed_liters > 80
)
limit 10;


--6. Analizando la intensidad de las rutas por ciudad de destino
explain analyze
SELECT 
    r.destination_city, 
    ROUND(AVG(r.distance_km), 2) AS distancia_promedio,
    MAX(r.distance_km) AS distancia_maxima,
    COUNT(t.trip_id) AS volumen_viajes
FROM routes r
JOIN trips t ON r.route_id = t.route_id
GROUP BY r.destination_city
HAVING AVG(r.distance_km) >= 450 -- Filtramos las que rondan o superan los 500km
ORDER BY distancia_promedio DESC;

--Query 7: Antiguedad de conductores
explain analyze
SELECT 
    first_name, 
    last_name, 
    hire_date,
    status
FROM drivers
WHERE hire_date < '2025-03-26' -- Conductores con más de 1 año en FleetLogix
  AND status = 'active'
ORDER BY hire_date ASC
LIMIT 10;

--Query 8: Calculo de eficiencia por Vehículo
SELECT 
    t.trip_id, 
    v.vehicle_type,
    t.total_weight_kg,
    v.capacity_kg,
    CASE 
        WHEN t.total_weight_kg > (v.capacity_kg * 0.9) THEN 'Carga Crítica (Full)'
        WHEN t.total_weight_kg BETWEEN (v.capacity_kg * 0.5) AND (v.capacity_kg * 0.9) THEN 'Carga Óptima'
        ELSE 'Subutilizado'
    END AS eficiencia_carga
FROM trips t
JOIN vehicles v ON t.vehicle_id = v.vehicle_id
WHERE t.status = 'completed'
LIMIT 20;

--Query Nivel avanzado
explain analyze 
WITH ConteoEntregas AS (
    -- BLOQUE: Subconsulta eficiente (Agrupada por viaje)
    SELECT trip_id, COUNT(*) as entregas_exitosas
    FROM deliveries 
    WHERE delivery_status = 'Delivered'
    GROUP BY trip_id
),
MetricasBase AS (
    -- BLOQUE: Window Functions (RANK y LAG)
    SELECT 
        t.trip_id,
        t.driver_id,
        v.vehicle_type,
        t.total_weight_kg,
        LAG(t.total_weight_kg) OVER (PARTITION BY t.driver_id ORDER BY t.trip_id) as peso_previo,
        COALESCE(ce.entregas_exitosas, 0) as entregas
    FROM trips t
    JOIN vehicles v ON t.vehicle_id = v.vehicle_id
    LEFT JOIN ConteoEntregas ce ON t.trip_id = ce.trip_id
)
-- BLOQUE: PIVOT Manual y Ranking Final
SELECT 
    d.first_name || ' ' || d.last_name AS conductor,
    mb.total_weight_kg as carga_actual,
    mb.entregas,
    RANK() OVER (ORDER BY mb.entregas DESC, mb.total_weight_kg DESC) as rank_eficiencia,
    -- PIVOT: Categorización por columnas
    MAX(CASE WHEN mb.vehicle_type = 'Camión Grande' THEN mb.total_weight_kg ELSE 0 END) AS kg_pesados,
    MAX(CASE WHEN mb.vehicle_type = 'Van' THEN mb.total_weight_kg ELSE 0 END) AS kg_ligeros,
    -- Comparación LAG
    CASE WHEN mb.total_weight_kg > mb.peso_previo THEN 'Subió' ELSE 'Bajó/Igual' END AS tendencia
FROM MetricasBase mb
JOIN drivers d ON mb.driver_id = d.driver_id
GROUP BY d.first_name, d.last_name, mb.total_weight_kg, mb.entregas, mb.peso_previo, mb.trip_id
ORDER BY rank_eficiencia ASC
LIMIT 15;
--Prueba 1, Query avanzada:
--Planning Time: 1.833 ms
--Execution Time: 3301.066 ms

--Prueba 2 (despues de Indexar):
--Planning Time: 1.321 ms
--Execution Time: 3121.893 ms

-- 1. El más importante: Optimiza el LAG y el RANK
-- Sigue el orden: driver_id (Partition) y trip_id (Order)
CREATE INDEX idx_trips_performance ON trips (driver_id, trip_id, total_weight_kg);

--2. Optimiza el conteo de entregas en la CTE
CREATE INDEX idx_deliveries_trip_status ON deliveries (trip_id, delivery_status);

-- 3. Agiliza la unión con vehículos y filtrado de estatus
CREATE INDEX idx_vehicles_type_id ON vehicles (vehicle_id, vehicle_type);
CREATE INDEX idx_trips_completed_status ON trips (status) WHERE status = 'completed';

-- 4. Cubre la unión de nombres de conductores
CREATE INDEX idx_drivers_lookup ON drivers (driver_id, first_name, last_name);