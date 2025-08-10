/**
 *
 *
 *
 *
 *
 *
 **/

#define __rom_start_insret__
static inline void rom_start_insret()
{
    asm(".insn s 0x5B, 4, x0, 0(x0)" //  0010 1111 => instr atomics
        :
);
}

#define __rom_stop_insret__
static inline void rom_stop_insret()
{
    asm(".insn s 0x5B, 4, x0, 1(x0)" //  0010 1111 => instr atomics
        :
);
}

#define __rom_detect_rop_timer__
static inline void rom_detect_rop_timer()
{
    asm(".insn s 0x5B, 4, x0, 3(x0)" //  0010 1111 => instr atomics
        :
);
}

#define __rom_read_z4__
static inline long rom_read_z4()
{
    long res;
    asm(".insn i 0x5B, 2, %[result], 27(x0)" //  0010 1111 => instr atomics
        :[result] "=r" (res)
);
    return res;
}

#define __rom_set_z4__
static inline void rom_set_z4(const long rs1)
{
    asm(".insn s 0x5B, 4, %[val_b], 28(%[val_a])" //  0010 1111 => instr atomics
        :
        :[val_a] "r" (rs1)
         ,[val_b] "r" (rs1)
);
}

#define __rom_read_hpc_detect_csca__
static inline long rom_read_hpc_detect_csca()
{
    long res;
    asm(".insn i 0x5B, 2, %[result], 29(x0)" //  0010 1111 => instr atomics
        :[result] "=r" (res)
);
    return res;
}

#define __rom_set_hpc_detect_csca__
static inline void rom_set_hpc_detect_csca()
{
    asm(".insn s 0x5B, 4, x0, 41(x0)" //  0010 1111 => instr atomics
        :
);
}

#define __rom_write_z0__
static inline void rom_write_z0()
{
    asm(".insn s 0x5B, 4, x0, 54(x0)" //  0010 1111 => instr atomics
        :
);
}

