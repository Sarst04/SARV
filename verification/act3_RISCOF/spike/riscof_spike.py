"""RISCOF reference plugin: Spike (golden model) with the standard arch-test layout @0x80000000.

Environment (set by verification/Makefile):  CROSS, SPIKE (spike binary), SPIKE_ISA (--isa string), JOBS.
"""
import os
import logging

import riscof.utils as utils
from riscof.pluginTemplate import pluginTemplate

logger = logging.getLogger()


class spike(pluginTemplate):
    __model__ = "spike"
    __version__ = "1.0"

    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        config = kwargs.get('config')
        if config is None:
            print("Please enter input file paths in configuration.")
            raise SystemExit(1)

        self.cross = os.environ.get('CROSS') or config.get('cross', 'riscv32-unknown-elf-')
        self.spike = os.environ.get('SPIKE') or config.get('spike', 'spike')
        self.isa = os.environ.get('SPIKE_ISA') or config.get(
            'isa', 'rv32imac_zicsr_zba_zbb_zbc_zbs_zicond_zca_zcb_zicclsm')
        self.extra_args = os.environ.get('SPIKE_ARGS', '')      # e.g. --misaligned for older Spike builds
        self.num_jobs = str(os.environ.get('JOBS') or config.get('jobs', 1))
        self.pluginpath = os.path.abspath(config['pluginpath'])
        self.isa_spec = os.path.abspath(config['ispec'])
        self.platform_spec = os.path.abspath(config['pspec'])
        self.target_run = not ('target_run' in config and config['target_run'] == '0')

    def initialise(self, suite, work_dir, archtest_env):
        self.work_dir = work_dir
        self.suite_dir = suite
        self.compile_cmd = (self.cross + 'gcc -march={0} -mabi=ilp32 -static -mcmodel=medany '
                            '-fvisibility=hidden -nostdlib -nostartfiles -g '
                            '-T ' + self.pluginpath + '/env/link.ld '
                            '-I ' + self.pluginpath + '/env '
                            '-I ' + archtest_env + ' {1} -o {2} {3}')

    def build(self, isa_yaml, platform_yaml):
        ispec = utils.load_yaml(isa_yaml)['hart0']
        assert 32 in ispec['supported_xlen'] and 64 not in ispec['supported_xlen']

    def runTests(self, testList):
        mk = os.path.join(self.work_dir, "Makefile." + self.name[:-1])
        if os.path.exists(mk):
            os.remove(mk)
        make = utils.makeUtil(makefilePath=mk)
        make.makeCommand = 'make -k -j' + self.num_jobs

        for testname in testList:
            entry = testList[testname]
            test = entry['test_path']
            test_dir = entry['work_dir']
            elf = 'ref.elf'
            sig_file = os.path.join(test_dir, self.name[:-1] + ".signature")
            macros = ' -D' + " -D".join(entry['macros'])
            cmd = self.compile_cmd.format(entry['isa'].lower(), test, elf, macros)
            if self.target_run:
                run = '{0} --isa={1} {2} +signature={3} +signature-granularity=4 {4}'.format(
                    self.spike, self.isa, self.extra_args, sig_file, elf)
            else:
                run = 'echo "NO RUN"'
            # RISCOF aborts if a signature file is missing: leave an empty one when compile/run fails
            make.add_target('@cd {0}; ({1}) > compile.log 2>&1 && ({2}) > run_spike.log 2>&1; [ -e {3} ] || : > {3};'.format(test_dir, cmd, run, sig_file))

        make.execute_all(self.work_dir)
        if not self.target_run:
            raise SystemExit(0)
