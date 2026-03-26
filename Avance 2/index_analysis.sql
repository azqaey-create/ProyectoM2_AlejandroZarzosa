-- Sigue el orden: driver_id (Partition) y trip_id (Order)
CREATE INDEX idx_trips_performance ON trips (driver_id, trip_id, total_weight_kg);

--2. Optimiza el conteo de entregas en la CTE
CREATE INDEX idx_deliveries_trip_status ON deliveries (trip_id, delivery_status);

-- 3. Agiliza la unión con vehículos y filtrado de estatus
CREATE INDEX idx_vehicles_type_id ON vehicles (vehicle_id, vehicle_type);
CREATE INDEX idx_trips_completed_status ON trips (status) WHERE status = 'completed';

-- 4. Cubre la unión de nombres de conductores
CREATE INDEX idx_drivers_lookup ON drivers (driver_id, first_name, last_name);