/* Kernels are loaded at BASE_ADDR (see code/constants.svh). */
SECTIONS
{
  . = 0x01000000;
  .text : { *(.text) }
}
