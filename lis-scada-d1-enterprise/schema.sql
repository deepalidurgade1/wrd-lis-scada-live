-- ============================================================================
-- MAHARASHTRA WRD — LIS SCADA & CANAL FLOW MONITORING SYSTEM (Cloudflare D1)
-- Copy and paste this entire file into Cloudflare D1 -> Console -> Execute
-- ============================================================================

CREATE TABLE IF NOT EXISTS districts (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL UNIQUE
);

CREATE TABLE IF NOT EXISTS divisions (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  department TEXT NOT NULL CHECK (department IN ('MECHANICAL', 'CIVIL')),
  district_id TEXT NOT NULL,
  FOREIGN KEY (district_id) REFERENCES districts(id)
);

CREATE TABLE IF NOT EXISTS schemes (
  id TEXT PRIMARY KEY,
  district_id TEXT NOT NULL,
  name TEXT NOT NULL,
  mech_division_id TEXT,
  civil_division_id TEXT,
  FOREIGN KEY (district_id) REFERENCES districts(id)
);

CREATE TABLE IF NOT EXISTS stages (
  id TEXT PRIMARY KEY,
  scheme_id TEXT NOT NULL,
  stage_number INTEGER NOT NULL,
  stage_name TEXT NOT NULL,
  pump_house_name TEXT DEFAULT '',
  installed_pumps INTEGER NOT NULL DEFAULT 0,
  design_discharge_per_pump REAL DEFAULT 0,
  avg_current_discharge_per_pump REAL DEFAULT 0,
  last_updated_by TEXT DEFAULT '',
  last_updated_at TEXT DEFAULT '',
  FOREIGN KEY (scheme_id) REFERENCES schemes(id)
);

CREATE TABLE IF NOT EXISTS pumps (
  id TEXT PRIMARY KEY,
  stage_id TEXT NOT NULL,
  pump_no INTEGER NOT NULL,
  status TEXT NOT NULL DEFAULT 'STANDBY' CHECK (status IN ('RUNNING', 'STANDBY', 'BREAKDOWN')),
  FOREIGN KEY (stage_id) REFERENCES stages(id) ON DELETE CASCADE,
  UNIQUE(stage_id, pump_no)
);

CREATE TABLE IF NOT EXISTS canals (
  id TEXT PRIMARY KEY,
  scheme_id TEXT NOT NULL,
  civil_division_id TEXT NOT NULL,
  canal_name TEXT NOT NULL,
  design_cumecs REAL DEFAULT 0,
  current_cumecs REAL DEFAULT 0,
  gauge_m REAL DEFAULT 0,
  status TEXT NOT NULL DEFAULT 'CLOSED' CHECK (status IN ('FLOWING', 'CLOSED', 'MAINTENANCE')),
  updated_by TEXT DEFAULT '',
  updated_at TEXT DEFAULT '',
  FOREIGN KEY (scheme_id) REFERENCES schemes(id)
);

CREATE TABLE IF NOT EXISTS users (
  username TEXT PRIMARY KEY,
  display_name TEXT NOT NULL,
  role TEXT NOT NULL CHECK (role IN ('ADMIN', 'MECH_DIV_OPERATOR', 'CIVIL_DIV_OPERATOR')),
  passcode TEXT NOT NULL,
  assigned_division_id TEXT,
  active INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS trends (
  date TEXT NOT NULL,
  scheme_id TEXT NOT NULL,
  pump_cumecs REAL DEFAULT 0,
  canal_cumecs REAL DEFAULT 0,
  PRIMARY KEY (date, scheme_id)
);

CREATE TABLE IF NOT EXISTS logs (
  id TEXT PRIMARY KEY,
  timestamp TEXT NOT NULL,
  module TEXT NOT NULL,
  unit TEXT NOT NULL,
  details TEXT DEFAULT '',
  cumecs REAL DEFAULT 0,
  officer TEXT DEFAULT '',
  remarks TEXT DEFAULT ''
);

-- Performance Indexes
CREATE INDEX IF NOT EXISTS idx_schemes_dist ON schemes(district_id);
CREATE INDEX IF NOT EXISTS idx_stages_scheme ON stages(scheme_id);
CREATE INDEX IF NOT EXISTS idx_pumps_stage ON pumps(stage_id);
CREATE INDEX IF NOT EXISTS idx_canals_scheme ON canals(scheme_id);
CREATE INDEX IF NOT EXISTS idx_logs_ts ON logs(timestamp DESC);

-- Initial Seed Data
INSERT OR IGNORE INTO districts (id, name) VALUES
  ('D-01', 'Sangli'),
  ('D-02', 'Satara'),
  ('D-03', 'Kolhapur'),
  ('D-04', 'Pune');

INSERT OR IGNORE INTO divisions (id, name, department, district_id) VALUES
  ('DIV-M1', 'Mechanical Division Sangli', 'MECHANICAL', 'D-01'),
  ('DIV-M2', 'Mechanical Division Satara', 'MECHANICAL', 'D-02'),
  ('DIV-C1', 'Sangli Irrigation Division (Civil)', 'CIVIL', 'D-01'),
  ('DIV-C2', 'Ogalewadi Irrigation Division (Civil)', 'CIVIL', 'D-02');

INSERT OR IGNORE INTO schemes (id, district_id, name, mech_division_id, civil_division_id) VALUES
  ('S-01', 'D-01', 'Mhaisal LIS', 'DIV-M1', 'DIV-C1'),
  ('S-02', 'D-02', 'Tembhu LIS', 'DIV-M2', 'DIV-C2'),
  ('S-03', 'D-01', 'Takari LIS', 'DIV-M1', 'DIV-C1');

INSERT OR IGNORE INTO stages (id, scheme_id, stage_number, stage_name, pump_house_name, installed_pumps, design_discharge_per_pump, avg_current_discharge_per_pump, last_updated_by, last_updated_at) VALUES
  ('ST-01', 'S-01', 1, 'Stage 1', 'Mhaisal Main PH', 20, 0.75, 0.70, 'EE Mech Sangli', '2026-12-25 08:00:00'),
  ('ST-02', 'S-01', 2, 'Stage 2', 'Mhaisal Stage-2 PH', 16, 0.70, 0.65, 'EE Mech Sangli', '2026-12-25 08:00:00'),
  ('ST-03', 'S-02', 1, 'Stage 1', 'Tembhu Stage-1 PH', 16, 0.80, 0.75, 'EE Mech Satara', '2026-12-25 08:00:00'),
  ('ST-04', 'S-03', 1, 'Stage 1', 'Takari Stage-1 PH', 12, 0.65, 0.62, 'EE Mech Sangli', '2026-12-25 08:00:00');

INSERT OR IGNORE INTO pumps (id, stage_id, pump_no, status) VALUES
  ('ST-01-P1', 'ST-01', 1, 'RUNNING'),
  ('ST-01-P2', 'ST-01', 2, 'RUNNING'),
  ('ST-01-P3', 'ST-01', 3, 'BREAKDOWN'),
  ('ST-01-P4', 'ST-01', 4, 'RUNNING'),
  ('ST-01-P5', 'ST-01', 5, 'RUNNING'),
  ('ST-01-P6', 'ST-01', 6, 'RUNNING'),
  ('ST-01-P7', 'ST-01', 7, 'STANDBY'),
  ('ST-01-P8', 'ST-01', 8, 'RUNNING'),
  ('ST-01-P9', 'ST-01', 9, 'RUNNING'),
  ('ST-01-P10', 'ST-01', 10, 'RUNNING'),
  ('ST-01-P11', 'ST-01', 11, 'BREAKDOWN'),
  ('ST-01-P12', 'ST-01', 12, 'RUNNING'),
  ('ST-01-P13', 'ST-01', 13, 'STANDBY'),
  ('ST-01-P14', 'ST-01', 14, 'RUNNING'),
  ('ST-01-P15', 'ST-01', 15, 'RUNNING'),
  ('ST-01-P16', 'ST-01', 16, 'STANDBY'),
  ('ST-01-P17', 'ST-01', 17, 'RUNNING'),
  ('ST-01-P18', 'ST-01', 18, 'RUNNING'),
  ('ST-01-P19', 'ST-01', 19, 'RUNNING'),
  ('ST-01-P20', 'ST-01', 20, 'STANDBY'),
  ('ST-02-P1', 'ST-02', 1, 'RUNNING'),
  ('ST-02-P2', 'ST-02', 2, 'RUNNING'),
  ('ST-02-P3', 'ST-02', 3, 'RUNNING'),
  ('ST-02-P4', 'ST-02', 4, 'BREAKDOWN'),
  ('ST-02-P5', 'ST-02', 5, 'RUNNING'),
  ('ST-02-P6', 'ST-02', 6, 'RUNNING'),
  ('ST-02-P7', 'ST-02', 7, 'RUNNING'),
  ('ST-02-P8', 'ST-02', 8, 'RUNNING'),
  ('ST-02-P9', 'ST-02', 9, 'STANDBY'),
  ('ST-02-P10', 'ST-02', 10, 'RUNNING'),
  ('ST-02-P11', 'ST-02', 11, 'RUNNING'),
  ('ST-02-P12', 'ST-02', 12, 'RUNNING'),
  ('ST-02-P13', 'ST-02', 13, 'STANDBY'),
  ('ST-02-P14', 'ST-02', 14, 'RUNNING'),
  ('ST-02-P15', 'ST-02', 15, 'RUNNING'),
  ('ST-02-P16', 'ST-02', 16, 'STANDBY'),
  ('ST-03-P1', 'ST-03', 1, 'RUNNING'),
  ('ST-03-P2', 'ST-03', 2, 'RUNNING'),
  ('ST-03-P3', 'ST-03', 3, 'RUNNING'),
  ('ST-03-P4', 'ST-03', 4, 'RUNNING'),
  ('ST-03-P5', 'ST-03', 5, 'BREAKDOWN'),
  ('ST-03-P6', 'ST-03', 6, 'RUNNING'),
  ('ST-03-P7', 'ST-03', 7, 'RUNNING'),
  ('ST-03-P8', 'ST-03', 8, 'RUNNING'),
  ('ST-03-P9', 'ST-03', 9, 'RUNNING'),
  ('ST-03-P10', 'ST-03', 10, 'STANDBY'),
  ('ST-03-P11', 'ST-03', 11, 'RUNNING'),
  ('ST-03-P12', 'ST-03', 12, 'RUNNING'),
  ('ST-03-P13', 'ST-03', 13, 'RUNNING'),
  ('ST-03-P14', 'ST-03', 14, 'STANDBY'),
  ('ST-03-P15', 'ST-03', 15, 'STANDBY'),
  ('ST-03-P16', 'ST-03', 16, 'STANDBY'),
  ('ST-04-P1', 'ST-04', 1, 'RUNNING'),
  ('ST-04-P2', 'ST-04', 2, 'RUNNING'),
  ('ST-04-P3', 'ST-04', 3, 'RUNNING'),
  ('ST-04-P4', 'ST-04', 4, 'RUNNING'),
  ('ST-04-P5', 'ST-04', 5, 'RUNNING'),
  ('ST-04-P6', 'ST-04', 6, 'RUNNING'),
  ('ST-04-P7', 'ST-04', 7, 'RUNNING'),
  ('ST-04-P8', 'ST-04', 8, 'RUNNING'),
  ('ST-04-P9', 'ST-04', 9, 'RUNNING'),
  ('ST-04-P10', 'ST-04', 10, 'RUNNING'),
  ('ST-04-P11', 'ST-04', 11, 'STANDBY'),
  ('ST-04-P12', 'ST-04', 12, 'STANDBY');

INSERT OR IGNORE INTO canals (id, scheme_id, civil_division_id, canal_name, design_cumecs, current_cumecs, gauge_m, status, updated_by, updated_at) VALUES
  ('CAN-01', 'S-01', 'DIV-C1', 'Mhaisal Main Canal (Ch. 0-22 km)', 14.50, 9.20, 2.15, 'FLOWING', 'EE Civil Sangli', '2026-12-25 08:00:00'),
  ('CAN-02', 'S-01', 'DIV-C1', 'Kavathemahankal Branch Canal', 6.00, 3.40, 1.45, 'FLOWING', 'EE Civil Sangli', '2026-12-25 08:00:00'),
  ('CAN-03', 'S-03', 'DIV-C1', 'Takari Main Canal', 7.80, 5.90, 1.80, 'FLOWING', 'EE Civil Sangli', '2026-12-25 08:00:00'),
  ('CAN-04', 'S-02', 'DIV-C2', 'Tembhu Main Canal', 12.80, 7.90, 2.05, 'FLOWING', 'EE Civil Satara', '2026-12-25 08:00:00');

INSERT OR IGNORE INTO users (username, display_name, role, passcode, assigned_division_id, active) VALUES
  ('admin', 'Executive Engineer (Super Admin)', 'ADMIN', 'wrd@2026', NULL, 1),
  ('mech_sangli', 'EE Mechanical Div. Sangli', 'MECH_DIV_OPERATOR', 'mech@2026', 'DIV-M1', 1),
  ('civil_sangli', 'EE Sangli Irrigation Div. (Civil)', 'CIVIL_DIV_OPERATOR', 'civil@2026', 'DIV-C1', 1);

INSERT OR IGNORE INTO trends (date, scheme_id, pump_cumecs, canal_cumecs) VALUES
  ('2026-12-11', 'S-01', 13.4, 12.43),
  ('2026-12-11', 'S-02', 10.33, 9.48),
  ('2026-12-11', 'S-03', 6.29, 5.76),
  ('2026-12-12', 'S-01', 13.6, 12.6),
  ('2026-12-12', 'S-02', 10.57, 9.68),
  ('2026-12-12', 'S-03', 6.09, 5.58),
  ('2026-12-13', 'S-01', 13.31, 12.35),
  ('2026-12-13', 'S-02', 10.56, 9.66),
  ('2026-12-13', 'S-03', 6.0, 5.5),
  ('2026-12-14', 'S-01', 12.64, 11.77),
  ('2026-12-14', 'S-02', 10.28, 9.44),
  ('2026-12-14', 'S-03', 6.04, 5.53),
  ('2026-12-15', 'S-01', 11.81, 11.06),
  ('2026-12-15', 'S-02', 9.81, 9.06),
  ('2026-12-15', 'S-03', 6.19, 5.67),
  ('2026-12-16', 'S-01', 11.12, 10.47),
  ('2026-12-16', 'S-02', 9.27, 8.61),
  ('2026-12-16', 'S-03', 6.45, 5.89),
  ('2026-12-17', 'S-01', 10.81, 10.2),
  ('2026-12-17', 'S-02', 8.78, 8.21),
  ('2026-12-17', 'S-03', 6.75, 6.16),
  ('2026-12-18', 'S-01', 10.98, 10.35),
  ('2026-12-18', 'S-02', 8.47, 7.96),
  ('2026-12-18', 'S-03', 7.07, 6.43),
  ('2026-12-19', 'S-01', 11.58, 10.87),
  ('2026-12-19', 'S-02', 8.41, 7.91),
  ('2026-12-19', 'S-03', 7.34, 6.67),
  ('2026-12-20', 'S-01', 12.4, 11.57),
  ('2026-12-20', 'S-02', 8.62, 8.08),
  ('2026-12-20', 'S-03', 7.53, 6.84),
  ('2026-12-21', 'S-01', 13.15, 12.21),
  ('2026-12-21', 'S-02', 9.04, 8.43),
  ('2026-12-21', 'S-03', 7.6, 6.9),
  ('2026-12-22', 'S-01', 13.56, 12.57),
  ('2026-12-22', 'S-02', 9.58, 8.86),
  ('2026-12-22', 'S-03', 7.55, 6.85),
  ('2026-12-23', 'S-01', 13.5, 12.52),
  ('2026-12-23', 'S-02', 10.09, 9.29),
  ('2026-12-23', 'S-03', 7.37, 6.7),
  ('2026-12-24', 'S-01', 12.99, 12.08),
  ('2026-12-24', 'S-02', 10.47, 9.59),
  ('2026-12-24', 'S-03', 7.11, 6.47),
  ('2026-12-25', 'S-01', 12.2, 11.4),
  ('2026-12-25', 'S-02', 10.6, 9.7),
  ('2026-12-25', 'S-03', 6.8, 6.2);

INSERT OR IGNORE INTO logs (id, timestamp, module, unit, details, cumecs, officer, remarks) VALUES
  ('LOG-INIT1', '2026-12-25 08:00:00', 'PUMP (MECH)', 'Mhaisal LIS · Stage 1', '14/20 Running | Brk: P-3, P-11', 9.80, 'EE Mech Sangli', 'Initial system sync'),
  ('LOG-INIT2', '2026-12-25 08:05:00', 'CANAL (CIVIL)', 'Mhaisal LIS · Main Canal', 'FLOWING (Gauge: 2.15 m)', 9.20, 'EE Civil Sangli', 'Rotation I active');
