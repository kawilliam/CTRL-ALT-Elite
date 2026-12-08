/* Kernels and compiled tests are loaded at BASE_ADDR (code/constants.svh).
   Sections are laid out in load order so a flat binary is a valid image. */
SECTIONS
{
  . = 0x01000000;
  .text   : { *(.text.main) *(.text*) }
  .rodata : { *(.rodata*) }
  .data   : { *(.data*)   }
  .bss    : { *(.bss*) *(COMMON) }
}
