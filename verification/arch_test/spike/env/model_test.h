#ifndef _COMPLIANCE_MODEL_H
#define _COMPLIANCE_MODEL_H
/* riscv-arch-test model macros for the Spike reference run (HTIF tohost to end the run) */

#if XLEN == 64
  #define ALIGNMENT 3
#else
  #define ALIGNMENT 2
#endif

#define RVMODEL_DATA_SECTION                                            \
  .pushsection .tohost,"aw",@progbits;                                  \
  .align 8; .global tohost; tohost: .dword 0;                           \
  .align 8; .global fromhost; fromhost: .dword 0;                       \
  .popsection;

#define RVMODEL_HALT                                                    \
  li x1, 1;                                                             \
1:                                                                      \
  sw x1, tohost, t2;                                                    \
  j 1b;

#define RVMODEL_BOOT

#define RVMODEL_DATA_BEGIN                                              \
  RVMODEL_DATA_SECTION                                                  \
  .align ALIGNMENT;                                                     \
  .global begin_signature; begin_signature:

#define RVMODEL_DATA_END                                                \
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
