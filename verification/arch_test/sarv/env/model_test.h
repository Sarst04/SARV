#ifndef _COMPLIANCE_MODEL_H
#define _COMPLIANCE_MODEL_H
/* riscv-arch-test model macros for the SARV RTL testbench (verification/tb/tb_verif.v) */

#if XLEN == 64
  #define ALIGNMENT 3
#else
  #define ALIGNMENT 2
#endif

/* Code runs from ROM (@0x0) but the test data lives in RAM (@0x80000000): copy the initial
 * image of .data (placed in ROM by link.ld) into RAM before the test starts.              */
#define RVMODEL_BOOT                                                    \
  la    t0, __data_lma;                                                 \
  la    t1, __data_start;                                               \
  la    t2, __data_end;                                                 \
1:                                                                      \
  bgeu  t1, t2, 2f;                                                     \
  lw    t3, 0(t0);                                                      \
  sw    t3, 0(t1);                                                      \
  addi  t0, t0, 4;                                                      \
  addi  t1, t1, 4;                                                      \
  j     1b;                                                             \
2:

/* A store to 0x20000000 ends the simulation (tb_verif.v); the signature is dumped from
 * [begin_signature, end_signature) by the testbench (+sig_begin/+sig_end).               */
#define RVMODEL_HALT                                                    \
  li    t0, 0x20000000;                                                 \
  sw    zero, 0(t0);                                                    \
1:                                                                      \
  j     1b;

#define RVMODEL_DATA_BEGIN                                              \
  .align ALIGNMENT;                                                     \
  .global begin_signature; begin_signature:

#define RVMODEL_DATA_END                                                \
  .align ALIGNMENT;                                                     \
  .global end_signature; end_signature:

#define RVMODEL_IO_INIT
#define RVMODEL_IO_WRITE_STR(_R, _STR)
#define RVMODEL_IO_CHECK()
#define RVMODEL_IO_ASSERT_GPR_EQ(_S, _R, _I)
#define RVMODEL_IO_ASSERT_SFPR_EQ(_F, _R, _I)
#define RVMODEL_IO_ASSERT_DFPR_EQ(_D, _R, _I)

#define RVMODEL_SET_MSW_INT
#define RVMODEL_CLEAR_MSW_INT
#define RVMODEL_CLEAR_MTIMER_INT
#define RVMODEL_CLEAR_MEXT_INT

#endif // _COMPLIANCE_MODEL_H
