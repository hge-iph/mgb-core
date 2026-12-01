"""Exercise configuration effects using synthetic inputs and compiled production routines."""
from __future__ import annotations

import argparse
from pathlib import Path
import struct
import subprocess
import tempfile
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'scripts'))
from migrate_parameter_inputs import float32, prepare_effective_parameters
import unittest

PARSER = argparse.ArgumentParser()
PARSER.add_argument('--driver', required=True, type=Path)
ARGS, REMAINING = PARSER.parse_known_args()
DRIVER = ARGS.driver.resolve()


class ModelSettings(unittest.TestCase):
    def run_model(self, mode='process', model='', routing='', wc=0.1, kinf=0, kint=0,
                  wm=100, fraction=100, dt=86400, restart=False, success=True, resistance=60, prepare=False):
        with tempfile.TemporaryDirectory(prefix='mgb-settings-') as directory:
            root = Path(directory)
            inputs = root / 'input'
            inputs.mkdir()
            (inputs / 'config.nml').write_text(f'''&model
 simulation_start="2001-01-01 00:00", simulation_end="2001-01-01 00:00",
 model_timestep={dt}, catchment_count=1, hru_count=1, subbasin_count=1,
 climate_region_count=1, first_subbasin=1, last_subbasin=1,
 {model}
/
&forcing use_radiation_timeseries=1, monthly_radiation_option=2 /
&routing routing_mode=0, downstream_boundary_slope=0, thread_count=1, courant_alpha=0.3,
 {routing}
/
&output /
''')
            blocks = ['vegetation', 'region', 'region 1', 'months',
                      f'{"land":10}' + f'{0.2:5.2f}'*12,
                      'LAI', 'months', f'{"land":10}' + f'{3:5.2f}'*12,
                      'height', 'months', f'{"land":10}' + f'{1:5.2f}'*12,
                      'resistance', 'months', f'{"land":10}' + f'{resistance:5.2f}'*12]
            (inputs / 'vegetation.par').write_text('\n'.join(blocks)+'\n')
            (inputs / 'climate.reg').write_text('region\n     1     1\n')
            row = f'{"land":10}' + ''.join(f'{x:8.3f}' for x in (wm, .3, 1, kint, .2, 0, wc, kinf))
            (inputs / 'soil.par').write_text('basin 1\nparameters\n'+row+'\n'+
                ''.join(f'{key:10}{1000:8.1f}\n' for key in ('CS', 'CI', 'CB'))+
                f'{"QB":10}{.01:8.6f}\n')
            (inputs / 'mini.gtp').write_text('catchment\n'+
                f'1 1 0 0 1 1 100 100 1 1 1 -1 2 0 10 1 0.03 {fraction}\n')
            if prepare:
                prepare_effective_parameters(inputs)
            if restart:
                (root / 'hotstart').mkdir()
                # One catchment and HRU: WM state + six stores/flows + canopy +
                # one routing endpoint (zero reaches) + catchment runoff.
                (inputs / 'mini.gtp').write_text((inputs / 'mini.gtp').read_text().replace('-1 2 0', '-1 1 0'))
                (root / 'hotstart' / 'runoff_state_2001010100.bin').write_bytes(struct.pack('=10f', 73, *([0]*9)))
                (root / 'hotstart' / 'inertial_state_2001010100.bin').write_bytes(struct.pack('=9d', *([0]*9)))
            result = subprocess.run([str(DRIVER), mode], cwd=root, text=True,
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
            if not success:
                self.assertNotEqual(result.returncode, 0, result.stdout)
                return result.stdout
            self.assertEqual(result.returncode, 0, result.stdout)
            lines = [line.split('RESULT', 1)[1] for line in result.stdout.splitlines() if 'RESULT' in line]
            return [float(value) for value in lines[-1].split()] if lines else []

    def test_omitted_settings_retain_defaults(self):
        result = self.run_model()
        self.assertAlmostEqual(result[0], 15, places=5)
        self.assertAlmostEqual(result[2]+result[3], 1.2, places=5)
        timestep, _, endpoints, *_ = self.run_model('routing')
        self.assertEqual(timestep, 3600)
        self.assertEqual(endpoints, 25)

    def test_absolute_resistance_and_reference_law(self):
        q, resistance = self.run_model('static')
        self.assertAlmostEqual(q, .333*100**.7, places=5)
        self.assertEqual(resistance, 60)
        q, _ = self.run_model('static', routing='reference_discharge_coefficient=2, reference_discharge_exponent=0.5')
        self.assertEqual(q, 20)

    def test_migrated_fractional_fields_through_compiled_readers(self):
        values = self.run_model('static_bits', resistance=.01, wc=.3, kint=30, prepare=True)
        expected = [float32(float32(.01)*float32(1.5)), float32(.1), float32(20)]
        self.assertEqual([int(value) for value in values],
                         [struct.unpack('<i', struct.pack('<f', value))[0] for value in expected])

    def test_cold_start_fraction_and_restart_precedence(self):
        for fraction in (0, .35, 1):
            with self.subTest(fraction=fraction):
                cold, restored = self.run_model('restart', model=f'initial_soil_water_fraction={fraction}', restart=True)
                self.assertAlmostEqual(cold, 100*fraction, places=4)
                self.assertEqual(restored, 73)

    def test_canopy_coefficient_retains_timestep_scaling(self):
        for dt in (3600, 86400):
            for capacity in (0, .4, .9):
                with self.subTest(dt=dt, capacity=capacity):
                    result = self.run_model(dt=dt, model=f'canopy_storage_per_lai={capacity}')
                    # Storage retained plus evaporated water equals the filled capacity.
                    self.assertAlmostEqual(result[2]+result[3], 3*capacity*dt/86400, places=5)
                    self.assertAlmostEqual(result[5], 10-3*capacity*dt/86400, places=5)

    def test_et_threshold_effect_and_rate_scaling(self):
        options = 'initial_soil_water_fraction=0.5, canopy_storage_per_lai=0, '
        dry = self.run_model('dry', model=options+'unrestricted_et_soil_water_fraction=0.8')
        wet = self.run_model('dry', model=options+'unrestricted_et_soil_water_fraction=0.4')
        self.assertGreater(wet[4], dry[4])
        hourly = self.run_model('dry', dt=3600, model=options+'unrestricted_et_soil_water_fraction=0.8')
        self.assertAlmostEqual(dry[4], 24*hourly[4], places=5)

    def test_supplied_wc_above_point_one_is_used(self):
        options = 'initial_soil_water_fraction=0.5, canopy_storage_per_lai=0'
        low = self.run_model('dry', wc=.1, model=options)
        high = self.run_model('dry', wc=.3, model=options)
        self.assertAlmostEqual(low[6], (50-10)/90, places=6)
        self.assertAlmostEqual(high[6], (50-30)/70, places=6)

    def test_supplied_infiltration_and_rate_units(self):
        options = 'initial_soil_water_fraction=0.5, canopy_storage_per_lai=0'
        for dt in (3600, 86400):
            for kinf in (0, 7, 50):
                with self.subTest(dt=dt, kinf=kinf):
                    # Kint=0 demonstrates that Kinf is neither derived nor capped.
                    result = self.run_model('flood', kint=0, kinf=kinf, dt=dt, model=options)
                    self.assertAlmostEqual(result[7], kinf*.5*dt/86400, places=5)

    def test_subsurface_state_limiter_timescale(self):
        options = 'initial_soil_water_fraction=0.9, canopy_storage_per_lai=0'
        default = self.run_model('dry', kint=1000, model=options)
        self.assertAlmostEqual(default[8], 9, places=5)
        for days in (5, 20):
            for dt in (3600, 86400):
                with self.subTest(days=days, dt=dt):
                    result = self.run_model('dry', kint=1000, dt=dt,
                        model=options+f', subsurface_drainage_timescale={days}')
                    self.assertAlmostEqual(result[8], 90/days*dt/86400, places=5)

    def test_nondefault_substeps_size_and_route(self):
        reaches = []
        for count in (1, 7, 24, 37):
            with self.subTest(count=count):
                timestep, reach_count, endpoints, first, last, outflow = self.run_model(
                    'routing', routing=f'muskingum_substep_count={count}')
                self.assertAlmostEqual(timestep*count, 86400, delta=.01)
                self.assertEqual(endpoints, count+1)
                self.assertAlmostEqual(first, .01, places=6)
                self.assertAlmostEqual(last, 1.01, places=6)
                self.assertGreater(outflow, .01)
                self.assertLessEqual(outflow, 1.011)
                reaches.append(reach_count)
        self.assertGreater(reaches[-1], reaches[0])

    def test_invalid_settings(self):
        cases = [
            ('model', 'initial_soil_water_fraction', ['-0.1', '1.1', 'NaN', 'Inf']),
            ('model', 'unrestricted_et_soil_water_fraction', ['0', '0.1', '1.1', 'NaN']),
            ('model', 'canopy_storage_per_lai', ['-1', 'NaN']),
            ('model', 'subsurface_drainage_timescale', ['0', '-1', 'NaN', 'Inf']),
            ('routing', 'reference_discharge_coefficient', ['0', '-1', 'NaN']),
            ('routing', 'reference_discharge_exponent', ['0', '-1', 'NaN']),
            ('routing', 'muskingum_substep_count', ['0', '-1', '1.5', 'NaN', 'Inf', '2147483647']),
        ]
        for group, key, values in cases:
            for value in values:
                with self.subTest(key=key, value=value):
                    output = self.run_model('config', **{group: f'{key}={value}'}, success=False)
                    self.assertIn(key.lower(), output.lower())

    def test_invalid_direct_soil_inputs(self):
        for wc in (-.1, 0, 1, 1.1, float('nan')):
            with self.subTest(wc=wc):
                self.assertIn('WC', self.run_model('static', wc=wc, success=False))
        for kinf in (-1, float('nan')):
            with self.subTest(kinf=kinf):
                self.assertIn('Kinf', self.run_model('static', kinf=kinf, success=False))
        self.run_model('static', wm=0, wc=0)



if __name__ == '__main__':
    unittest.main(argv=[__file__, *REMAINING])
