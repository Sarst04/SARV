"""RISCOF DUT plugin: SARV RTL simulated with the Verilator testbench (verification/tb/tb_verif.v).

Each test is compiled for the SARV memory map (sarv/env/link.ld), the ROM image is built and the
simulator is run by sarv/run_dut.py, which dumps [begin_signature, end_signature) as the signature.
Environment (set by verification/Makefile):  CROSS = toolchain prefix,  SARV_TB = simulator binary,
JOBS = parallel tests.
"""
import os
import sys
import logging

import riscof.utils as utils
from riscof.pluginTemplate import pluginTemplate

logger = logging.getLogger()


class sarv(pluginTemplate):
    __model__ = "sarv"
    __version__ = "1.8"

    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        config = kwargs.get('config')
        if config is None:
            print("Please enter input file paths in configuration.")
            raise SystemExit(1)

        self.cross = os.environ.get('CROSS') or config.get('cross', 'riscv32-unknown-elf-')
        self.tb = os.environ.get('SARV_TB') or config.get('tb')
        if not self.tb or not os.path.exists(self.tb):
            print("SARV simulator not found (SARV_TB='%s'); run through 'make arch-test'." % self.tb)
            raise SystemExit(1)
        self.num_jobs = str(os.environ.get('JOBS') or config.get('jobs', 1))
        self.pluginpath = os.path.abspath(config['pluginpath'])
        self.isa_spec = os.path.abspath(config['ispec'])
        self.platform_spec = os.path.abspath(config['pspec'])
        self.target_run = not ('target_run' in config and config['target_run'] == '0')

    def initialise(self, suite, work_dir, archtest_env):
        self.work_dir = work_dir
        self.suite_dir = suite
        # SARV has a split memory map, so use the absolute (medlow) code model
        self.compile_cmd = (self.cross + 'gcc -march={0} -mabi=ilp32 -static -mcmodel=medlow '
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
            elf = 'dut.elf'
            sig_file = os.path.join(test_dir, self.name[:-1] + ".signature")
            macros = ' -D' + " -D".join(entry['macros'])
            cmd = self.compile_cmd.format(entry['isa'].lower(), test, elf, macros)
            if self.target_run:
                run = 'CROSS={0} SARV_TB={1} {2} {3}/run_dut.py {4} {5}'.format(
                    self.cross, self.tb, sys.executable, self.pluginpath, elf, sig_file)
            else:
                run = 'echo "NO RUN"'
            # RISCOF aborts if a signature file is missing: leave an empty one when compile/run fails
            make.add_target('@cd {0}; ({1}) > compile.log 2>&1 && ({2}) > run_dut.log 2>&1; [ -e {3} ] || : > {3};'.format(test_dir, cmd, run, sig_file))

        make.execute_all(self.work_dir)
        if not self.target_run:
            raise SystemExit(0)
