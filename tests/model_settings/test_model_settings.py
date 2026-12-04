"""Exercise configuration effects using synthetic inputs and compiled production routines."""
from __future__ import annotations

import argparse
from pathlib import Path
import struct
import subprocess
import tempfile
import unittest

PARSER = argparse.ArgumentParser()
PARSER.add_argument('--driver', required=True, type=Path)
ARGS, REMAINING = PARSER.parse_known_args()
DRIVER = ARGS.driver.resolve()


class ModelSettings(unittest.TestCase):
    def run_model(self, mode='process', model='', routing='', wc=0.1, kinf=0, kint=0,
                  wm=100, fraction=100, dt=86400, restart=False, success=True, water_fraction=None, river_length=100,
                  boundary=None, boundary_header='', controller_checkpoint=None, boundary_gain=0, consecutive=1, river_inputs=None):
        with tempfile.TemporaryDirectory(prefix='mgb-settings-') as directory:
            root = Path(directory)
            inputs = root / 'input'
            inputs.mkdir()
            hru_count = 2 if water_fraction is not None else 1
            (inputs / 'config.nml').write_text(f'''&model
 simulation_start="2001-01-01 00:00", simulation_end="2001-01-01 00:00",
 model_timestep={dt}, catchment_count=1, hru_count={hru_count}, subbasin_count=1,
 climate_region_count=1, first_subbasin=1, last_subbasin=1,
 {model}
/
&forcing use_radiation_timeseries=1, monthly_radiation_option=2 /
&routing routing_mode=0, downstream_boundary_slope=0, thread_count=1, courant_alpha=0.3,
 {f'assimilation_min_consecutive_observations={consecutive},' if consecutive is not None else ''}
 {routing}
/
&output /
''')
            hru_names = ['land'] if water_fraction is None else ['land', 'water']
            blocks = ['vegetation', 'region', 'region 1']
            for heading, value in (('months', .2), ('LAI\nmonths', 3),
                                   ('height\nmonths', 1), ('resistance\nmonths', 60)):
                blocks.append(heading)
                for name in hru_names:
                    blocks.append(f'{name:10}' + f'{value:5.2f}'*12)
            (inputs / 'vegetation.par').write_text('\n'.join(blocks)+'\n')
            (inputs / 'climate.reg').write_text('region\n     1     1\n')
            row = f'{"land":10}' + ''.join(f'{x:8.3f}' for x in (wm, .3, 1, kint, .2, 0, wc, kinf))
            rows = row+'\n'
            if water_fraction is not None:
                rows += f'{"water":10}' + ''.join(f'{x:8.3f}' for x in (0, .3, 1, 0, .2, 0, 0, 0))+'\n'
            (inputs / 'soil.par').write_text('basin 1\nparameters\n'+rows+
                ''.join(f'{key:10}{1000:8.1f}\n' for key in ('CS', 'CI', 'CB'))+
                f'{"QB":10}{.01:8.6f}\n')
            fractions = str(fraction) if water_fraction is None else f'{100-water_fraction} {water_fraction}'
            (inputs / 'mini.gtp').write_text('catchment\n'+
                f'1 1 0 0 1 1 100 {river_length} 1 1 1 -1 2 0 10 1 0.03 {fractions}\n')
            if boundary is not None:
                condition, interpretation, samples, *settings = boundary
                downstream = condition.startswith('downstream ')
                bank = 'boundary' if downstream else 'assimilation'
                if not downstream:
                    routing_text = (inputs / 'config.nml').read_text().replace('boundaries_enabled', 'assimilation_enabled')
                    if settings:
                        try:
                            fraction = float(settings[0]) / dt
                        except ValueError:
                            fraction = settings[0]
                        routing_text = routing_text.replace('&routing ', f'&routing assimilation_timescale_fraction={fraction}, ')
                    elif 'assimilation_timescale_fraction' not in routing_text:
                        routing_text = routing_text.replace('&routing ', '&routing assimilation_timescale_fraction=1, ')
                        if mode == 'assimilation_settings':
                            routing_text = routing_text.replace('assimilation_timescale_fraction=1, ', '')
                    (inputs / 'config.nml').write_text(routing_text)
                    gain = settings[1] if len(settings) > 1 else boundary_gain
                    if condition == 'stage' and len(settings) < 2:
                        gain = None
                    if boundary_header:
                        header = boundary_header
                        if len(settings) < 2 and 'kp' in header and condition == 'discharge':
                            gain = None
                    else:
                        header = '# site_id catchment condition mode series_id kp\n' if gain is not None else ''
                    settings = [] if gain is None else [str(gain)]
                    boundary_header = header
                (inputs / ('boundaries.txt' if downstream else 'assimilation.txt')).write_text(boundary_header +
                    f'control 1 {condition} {interpretation} series {" ".join(settings)}\n')
                (inputs / f'{bank}_series').mkdir()
                (inputs / f'{bank}_series/series.txt').write_text(samples)
            for name, text in (river_inputs or {}).items():
                target = inputs / name
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_text(text)
            if restart:
                (root / 'hotstart').mkdir()
                # One catchment and HRU: WM state + six stores/flows + canopy +
                # one routing endpoint (zero reaches) + catchment runoff.
                (inputs / 'mini.gtp').write_text((inputs / 'mini.gtp').read_text().replace('-1 2 0', '-1 1 0'))
                (root / 'hotstart' / 'runoff_state_2001010100.bin').write_bytes(struct.pack('=10f', 73, *([0]*9)))
                (root / 'hotstart' / 'inertial_state_2001010100.bin').write_bytes(struct.pack('=9d', *([0]*9)))
                if controller_checkpoint is not None:
                    (root / 'hotstart/assimilation_state_2001010100.txt').write_text(controller_checkpoint)
            result = subprocess.run([str(DRIVER), mode], cwd=root, text=True,
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
            if not success:
                self.assertNotEqual(result.returncode, 0, result.stdout)
                return result.stdout
            self.assertEqual(result.returncode, 0, result.stdout)
            lines = [line.split('RESULT', 1)[1] for line in result.stdout.splitlines() if 'RESULT' in line]
            if mode in ('boundary', 'gate_trace', 'gate_pi', 'outlet_trace'):
                return [[float(value) for value in line.split()] for line in lines]
            return [float(value) for value in lines[-1].split()] if lines else []

    def test_independent_boundary_and_assimilation_banks(self):
        samples = '2001 1 1 0 10\n2001 1 1 1 10\n'
        files = {'boundaries.txt': 'same 1 downstream discharge instantaneous data\n',
                 'boundary_series/data.txt': samples,
                 'assimilation.txt': 'same 1 discharge instantaneous data\n',
                 'assimilation_series/data.txt': samples}
        for hydraulic, observations in [(0,0),(1,0),(0,1),(1,1)]:
            with self.subTest(hydraulic=hydraulic, observations=observations):
                active_files = {key: value for key,value in files.items()
                    if (key.startswith('boundar') and hydraulic) or (key.startswith('assimilat') and observations)}
                result = self.run_model('river_inputs', dt=3600, routing=f'routing_mode=1, '
                    f'boundaries_enabled={hydraulic}, assimilation_enabled={observations}', river_inputs=active_files)
                self.assertEqual(result, [hydraulic, observations, 15*hydraulic, 57*3600*observations])
        for filename, record, message in [
            ('boundaries.txt', 'same 1 discharge instantaneous data\n', 'downstream'),
            ('assimilation.txt', 'same 1 prescription discharge instantaneous data\n', 'kp column header'),
            ('assimilation.txt', '# site_id catchment condition mode series_id timescale_seconds kp\n'
             'same 1 discharge instantaneous data 900 4\n', 'Invalid assimilation header'),
            ('assimilation.txt', '# site_id catchment condition mode series_id timescale_seconds\n'
             'same 1 discharge instantaneous data 900\n', 'settings are global'),
            ('assimilation.txt', 'same 1 discharge instantaneous data 4\n', 'kp column header'),
            ('assimilation.txt', files['assimilation.txt']*2, 'Multiple observations'),
            ('boundaries.txt', files['boundaries.txt']*2, 'Duplicate downstream')]:
            with self.subTest(record=record):
                invalid = {**files, filename: record}
                self.assertIn(message, self.run_model('river_inputs',dt=3600,
                    routing='routing_mode=1,boundaries_enabled=1,assimilation_enabled=1',
                    river_inputs=invalid,success=False))

    def test_boundary_missing_samples_and_interpolation(self):
        def evaluate(condition, interpretation, samples, success=True):
            return self.run_model('boundary', dt=3600, routing='boundaries_enabled=1',
                                  boundary=(condition, interpretation, samples), success=success)

        for condition in ('discharge', 'stage'):
            for gap in ('', '2001 1 1 1\n', '2001 1 1 1 nA\n'):
                with self.subTest(condition=condition, gap=gap):
                    samples = '2001 1 1 0 10\n'+gap+'2001 1 1 2 0\n'
                    rows = evaluate(condition, 'instantaneous', samples)
                    active = 0 if condition == 'discharge' else 2
                    self.assertEqual([row[active] for row in rows], [1, 0, 1])
                    self.assertEqual([row[active+1] for row in rows], [10, 0, 0])
            rows = evaluate(condition, 'instantaneous', '')
            self.assertTrue(all(value == 0 for row in rows for value in row))
            samples = '2001 1 1 0 10\n2001 1 1 1 NA\n2001 1 1 2\n2001 1 1 3 40\n'
            rows = evaluate(condition, 'interpolated', samples)
            if condition == 'discharge':
                self.assertEqual([row[1] for row in rows], [15, 25, 35])
                self.assertEqual([row[4] for row in rows], [15, 40, 75])
                self.assertEqual(rows[-1][5:], [130*3600, 130*3600, 0])
            else:
                self.assertEqual([row[3] for row in rows], [10, 20, 30])
        for retired in ('constant', 'interval_mean'):
            self.assertIn('expected instantaneous or interpolated',
                          evaluate('discharge', retired, '', success=False))
        self.assertIn('two valid samples',
                      evaluate('stage', 'interpolated', '2001 1 1 0 NA\n', success=False))

        for invalid in ('NaN', 'Inf'):
            self.assertIn('Nonfinite', evaluate('discharge', 'instantaneous',
                                               f'2001 1 1 0 {invalid}\n', success=False))
        self.assertIn('increase strictly', evaluate('stage', 'instantaneous',
                                                    '2001 1 1 0 NA\n2001 1 1 0 2\n', success=False))
        self.assertIn('does not cover', evaluate('stage', 'interpolated',
                                                '2001 1 1 1 10\n2001 1 1 2 20\n', success=False))
        self.assertIn('align', self.run_model('boundary', dt=7200, routing='boundaries_enabled=1',
                                             boundary=('stage', 'instantaneous', '2001 1 1 1 20\n'),
                                             success=False))

    def test_discharge_controller_persists_across_gaps_without_amplitude_limit(self):
        def run(samples, *settings, success=True, kind='discharge'):
            return self.run_model('boundary', dt=3600, routing='boundaries_enabled=1',
                                  boundary=(kind, 'instantaneous', samples, *settings), success=success)
        rows = run('2001 1 1 0 1000\n2001 1 1 1 NA\n2001 1 1 2 -400\n', '7200')
        self.assertEqual([row[4] for row in rows], [500, 500, 300])
        self.assertEqual(rows[-1][5:], [1300*3600, 1300*3600, 0])
        rows = run('2001 1 1 0 -1000\n2001 1 1 1 NA\n', '3600')
        self.assertEqual([row[4] for row in rows], [-100, -100, -100])
        for settings in [('0',), ('NaN',)]:
            run('', *settings, success=False)


    def test_held_withdrawal_survives_a_water_shortage(self):
        result = self.run_model('gap_shortage', dt=3600, routing='boundaries_enabled=1',
                                boundary=('discharge', 'instantaneous', '2001 1 1 0 -10\n'))
        self.assertEqual(result, [-36000, 0, -10, -36000, -10])

    def test_pi_column_and_gap_response(self):
        header = '# site_id catchment condition mode series_id kp\n'
        samples = '2001 1 1 0 10\n2001 1 1 1 NA\n2001 1 1 2 4\n'
        def run(gain, **options):
            return self.run_model('boundary', dt=3600, routing='boundaries_enabled=1', boundary_header=header,
                                  boundary=('discharge', 'instantaneous', samples, '7200', gain), **options)
        rows = run('2')
        self.assertEqual([row[4] for row in rows], [25, 25, 15])
        self.assertEqual(rows[-1][5:], [65*3600, 65*3600, 0])
        old_header = '# site_id catchment condition mode series_id\n'
        self.assertIn('kp column header', self.run_model('boundary', dt=3600, routing='boundaries_enabled=1',
            boundary_header=header + old_header, boundary=('discharge', 'instantaneous', samples, '7200', '2'), success=False))
        integral = self.run_model('boundary', dt=3600, routing='boundaries_enabled=1',
                                  boundary=('discharge', 'instantaneous', samples, '7200'))
        self.assertEqual(run('0'), integral)
        # A labelled header can omit the optional gain in existing rows.
        self.assertEqual(self.run_model('boundary', dt=3600, routing='boundaries_enabled=1', boundary_header=header,
                                        boundary=('discharge', 'instantaneous', samples, '7200')), run('4'))
        for invalid in ['-1', 'NaN', 'Inf', 'kp=2']:
            run(invalid, success=False)
        for fields in [header.replace('series_id kp', 'kp series_id'),
                       header.replace('series_id', 'series')]:
            self.assertIn('Invalid assimilation header', self.run_model('boundary', dt=3600,
                routing='boundaries_enabled=1', boundary_header=fields,
                boundary=('discharge', 'instantaneous', samples, '7200', '2'), success=False))
        self.assertIn('discharge observations', self.run_model('boundary', dt=3600, routing='boundaries_enabled=1',
            boundary_header=header, boundary=('stage', 'instantaneous', samples, '7200', '1'), success=False))
        self.run_model('boundary', dt=3600, routing='boundaries_enabled=1', boundary_header=header,
                       boundary=('stage', 'instantaneous', samples, '7200', '0'))
        # A finite gain has no imposed amplitude ceiling.
        large = run('120')
        self.assertEqual(large[0][4], 1205)
        self.assertIn('Nonfinite PI correction', run('1e308', success=False))

    def test_discharge_default_gain_is_four_and_stage_gain_is_zero(self):
        for condition, gain in [('discharge', 4), ('stage', 0)]:
            self.assertEqual(self.run_model('boundary_gain', dt=3600, routing='boundaries_enabled=1',
                boundary=(condition, 'instantaneous', ''), boundary_gain=None), [gain])
        header = '# site_id catchment condition mode series_id kp\n'
        for gain in (0, 2):
            self.assertEqual(self.run_model('boundary_gain', dt=3600, routing='boundaries_enabled=1',
                boundary_header=header, boundary=('discharge', 'instantaneous', '', '3600', str(gain))), [gain])

    def test_assimilation_timescale_fraction_and_global_observation_default(self):
        for dt in (3600, 86400):
            result = self.run_model('assimilation_settings', dt=dt, routing='boundaries_enabled=1',
                boundary=('stage', 'instantaneous', ''), consecutive=None)
            self.assertEqual(result, [.2*dt, .2, 3, 0])
        self.assertEqual(self.run_model('assimilation_settings', dt=3600,
            routing='boundaries_enabled=1,assimilation_timescale_fraction=0.25',
            boundary=('discharge', 'instantaneous', ''), boundary_gain=None, consecutive=None), [900,.25,3,4])
        self.assertEqual(self.run_model('assimilation_settings', dt=3600,
            routing='boundaries_enabled=1,assimilation_timescale_fraction=2',
            boundary=('stage', 'instantaneous', '')), [7200,2,1,0])

    def test_consecutive_observation_gate_counts_outer_steps_and_preserves_zero(self):
        samples = '2001 1 1 0 10\n2001 1 1 1 11\n2001 1 1 2 0\n2001 1 1 3 NA\n'+''.join(
            f'2001 1 1 {hour} {-hour}\n' for hour in range(4,8))
        for condition in ('discharge','stage'):
            rows = self.run_model('gate_trace', dt=3600, routing='boundaries_enabled=1',
                boundary=(condition,'instantaneous',samples), consecutive=None)
            self.assertEqual([row[0] for row in rows], [1,1,1,0,1,1,1,1])
            self.assertEqual([row[1] for row in rows], [0,0,1,0,0,0,1,1])
            self.assertEqual([row[2] for row in rows], [0,0,1,0,0,0,1,1])
            self.assertEqual([row[3] for row in rows], [1,2,3,0,1,2,3,4])
        rows = self.run_model('gate_trace', dt=3600, routing='boundaries_enabled=1',
            boundary=('stage','instantaneous',samples), consecutive=2)
        self.assertEqual([row[1] for row in rows], [0,1,1,0,0,1,1,1])

    def test_gate_preserves_flow_and_pi_residual_through_incomplete_windows(self):
        samples=''.join(f'2001 1 1 {hour} '+('NA' if hour==3 else '10')+'\n' for hour in range(8))
        header='# site_id catchment condition mode series_id kp\n'
        rows=self.run_model('gate_pi',dt=3600,routing='boundaries_enabled=1',boundary_header=header,
            boundary=('discharge','instantaneous',samples,'3600','4'),consecutive=None)
        self.assertEqual([row[0] for row in rows], [7,7,20,20,20,20,25,30])
        self.assertEqual([row[1] for row in rows], [7,7,20,20,20,20,25,30])
        self.assertEqual([row[2] for row in rows], [3,3,5,5,5,5,5,5])

    def test_gate_uses_prestart_observations_and_leaves_interpolation_and_outlets_active(self):
        rows=self.run_model('gate_trace',dt=3600,routing='boundaries_enabled=1',consecutive=None,
            boundary=('stage','instantaneous','2000 12 31 22 10\n2000 12 31 23 10\n2001 1 1 0 10\n'))
        self.assertEqual(rows[0], [1,1,1,3])
        rows=self.run_model('gate_trace',dt=3600,routing='boundaries_enabled=1',consecutive=None,
            boundary=('stage','interpolated','2001 1 1 0 10\n2001 1 1 8 10\n'))
        self.assertTrue(all(row==[1,1,1,0] for row in rows))
        rows=self.run_model('outlet_trace',dt=3600,routing='routing_mode=1,boundaries_enabled=1',consecutive=None,
            boundary=('downstream discharge','instantaneous','2001 1 1 0 10\n'))
        self.assertEqual(rows[0], [1,1,1,0])

    def test_valid_observation_streak_survives_restart_without_prestart_input(self):
        result=self.run_model('gate_restart',dt=3600,restart=True,routing='boundaries_enabled=1',consecutive=None,
            boundary=('stage','instantaneous','2001 1 1 0 10\n2001 1 1 1 10\n2001 1 1 2 10\n'))
        self.assertEqual(result, [2,1,1,3,0,7,3])

    def test_versioned_observation_window_and_legacy_companions(self):
        records=[('MGB_ASSIMILATION_STATE_V1\ncontrol 1 7 3 2 1234\n',[7,3,2,1234]),
                 ('control 1 7 3\n',[7,3,0,-1]),('control 1 7\n',[7,0,0,-1])]
        for record,expected in records:
            self.assertEqual(self.run_model('window_state',dt=3600,restart=True,routing='boundaries_enabled=1',
                boundary=('stage','instantaneous',''),controller_checkpoint=record,consecutive=None),expected)
        for malformed in ['MGB_ASSIMILATION_STATE_V2\n','MGB_ASSIMILATION_STATE_V1\ncontrol 1 7 3\n',
                          'MGB_ASSIMILATION_STATE_V1\ncontrol 1 7 3 -1 0\n',
                          'MGB_ASSIMILATION_STATE_V1\ncontrol 1 7 3 1.5 0\n',
                          'MGB_ASSIMILATION_STATE_V1\ncontrol 1 7 3 1 -1\n',
                          'MGB_ASSIMILATION_STATE_V1\ncontrol 1 7 3 1 NaN\n',
                          'MGB_ASSIMILATION_STATE_V1\ncontrol 1 7 3 1 0 extra\n']:
            self.run_model('window_state',dt=3600,restart=True,routing='boundaries_enabled=1',
                boundary=('stage','instantaneous',''),controller_checkpoint=malformed,consecutive=None,success=False)

    def test_pi_history_and_withdrawal_survive_a_water_shortage(self):
        header = '# site_id catchment condition mode series_id kp\n'
        result = self.run_model('gap_shortage', dt=3600, routing='boundaries_enabled=1', boundary_header=header,
                                boundary=('discharge', 'instantaneous', '2001 1 1 0 -10\n', '3600', '2'))
        self.assertEqual(result, [-36000, 0, -10, -36000, -10])

    def test_pi_checkpoint_reads_previous_errors_and_older_records(self):
        header = '# site_id catchment condition mode series_id kp\n'
        for checkpoint, expected in [(None, [0, 12.5, 17.5, 17.5]),
                                      ('control 1 7\n', [7, 19.5, 24.5, 24.5]),
                                      ('control 1 7 3\n', [7, 13.5, 18.5, 18.5])]:
            with self.subTest(checkpoint=checkpoint):
                result = self.run_model('controller_restart', dt=3600, restart=True,
                    routing='boundaries_enabled=1', boundary_header=header, controller_checkpoint=checkpoint,
                    boundary=('discharge', 'instantaneous', '2001 1 1 0 10\n', '3600', '2'))
                self.assertEqual(result, expected)
        for error in ['NaN', 'Inf', 'invalid']:
            self.run_model('controller_restart', dt=3600, restart=True, routing='boundaries_enabled=1',
                boundary_header=header, controller_checkpoint=f'control 1 7 {error}\n',
                boundary=('discharge', 'instantaneous', '2001 1 1 0 10\n', '3600', '2'), success=False)

    def test_controller_checkpoint(self):
        restored = self.run_model('controller_restart', dt=3600, restart=True, routing='boundaries_enabled=1',
                                  boundary=('discharge', 'instantaneous', '2001 1 1 0 10\n'))
        self.assertEqual(restored, [0, 2.5, 5.5, 5.5])

    def test_mc_lateral_hydrograph_and_budget(self):
        for mode in ('mc_reach', 'mc_headwater'):
            for target, expected_q, volume, storage in [(10, 8, 18000, 5400), (0, .5, -4500, 0)]:
                with self.subTest(mode=mode, target=target):
                    result = self.run_model(mode, dt=3600, routing='boundaries_enabled=1,muskingum_substep_count=2',
                                            boundary=('discharge', 'instantaneous', f'2001 1 1 0 {target}\n', '3600'))
                    self.assertEqual(result[:3], [expected_q, volume, 0])
                    self.assertEqual(result[-1], 2)
                    if mode == 'mc_reach':
                        self.assertEqual(result[3], storage)

    def test_mc_correction_is_retained_during_missing_observations(self):
        for mode in ('mc_gap_reach', 'mc_gap_headwater'):
            result = self.run_model(mode, dt=3600, routing='boundaries_enabled=1,muskingum_substep_count=2',
                                    boundary=('discharge', 'instantaneous', '2001 1 1 0 10\n', '3600'))
            self.assertEqual(result[0], 8)
            self.assertEqual(result[1], result[3]*3600)
            self.assertEqual(result[2], 0)
            self.assertEqual(result[3], result[4])

    def test_mc_pi_uses_the_shared_controller_and_retains_its_correction(self):
        header = '# site_id catchment condition mode series_id kp\n'
        for mode in ('mc_gap_reach', 'mc_gap_headwater'):
            result = self.run_model(mode, dt=3600, routing='boundaries_enabled=1,muskingum_substep_count=2',
                boundary_header=header, boundary=('discharge', 'instantaneous', '2001 1 1 0 10\n', '3600', '0.25'))
            self.assertGreater(result[0], 0)
            self.assertNotEqual(result[0], 8)
            self.assertEqual(result[1], result[3]*3600)
            self.assertEqual(result[2], 0)
            self.assertEqual(result[3], result[4])

    def test_mc_fractional_substeps_close_at_last_observation(self):
        for mode in ('mc_reach', 'mc_headwater'):
            result = self.run_model(mode, dt=3600, routing='boundaries_enabled=1,muskingum_substep_count=11',
                                    boundary=('discharge', 'interpolated', '2001 1 1 0 10\n2001 1 1 1 10\n'))
            self.assertGreater(result[1], 0)

    def test_raw_reader_preserves_inputs_before_model_preparation(self):
        fraction, length = self.run_model('raw', wc=0, routing='routing_mode=1', water_fraction=20, river_length=1)
        self.assertEqual(fraction, 80)
        self.assertEqual(length, 1)
        land, water, length = self.run_model('prepared', routing='routing_mode=1', water_fraction=20, river_length=1)
        self.assertEqual(land, 100)
        self.assertEqual(water, 0)
        self.assertEqual(length, 2.5)
        self.run_model('prepared', wc=0, routing='routing_mode=1', water_fraction=20, success=False)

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
                    # Interception leaves the observed precipitation intact.
                    self.assertEqual(result[5], 10)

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
            ('model', 'soil_method', ['0', '2']),
            ('model', 'et_method', ['0', '2']),
            ('model', 'initial_soil_water_fraction', ['-0.1', '1.1', 'NaN', 'Inf']),
            ('model', 'unrestricted_et_soil_water_fraction', ['0', '0.1', '1.1', 'NaN']),
            ('model', 'canopy_storage_per_lai', ['-1', 'NaN']),
            ('model', 'subsurface_drainage_timescale', ['0', '-1', 'NaN', 'Inf']),
            ('routing', 'reference_discharge_coefficient', ['0', '-1', 'NaN']),
            ('routing', 'reference_discharge_exponent', ['0', '-1', 'NaN']),
            ('routing', 'muskingum_substep_count', ['0', '-1', '1.5', 'NaN', 'Inf', '2147483647']),
            ('routing', 'assimilation_timescale_fraction', ['0','-0.2','NaN','Inf','1e308']),
            ('routing', 'assimilation_min_consecutive_observations', ['0','-1','1.5','NaN','Inf','2147483648']),
        ]
        for group, key, values in cases:
            for value in values:
                with self.subTest(key=key, value=value):
                    output = self.run_model('config', **{group: f'{key}={value}'}, success=False)
                    self.assertIn(key.lower(), output.lower())

    def test_retired_reservoir_keys(self):
        for key in ('reservoir_method', 'reservoir_count', 'reservoir_substitution_enabled'):
            with self.subTest(key=key):
                output = self.run_model('config', model=f'{key}=0', success=False)
                self.assertIn('retired reservoir keys', output.lower())
                self.assertIn('assimilation_enabled', output.lower())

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
