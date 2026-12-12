    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
    SET LR0 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    SET LR3 CR0 ;;
    INC LR3 64 ;;
    BEQ {{ cr.width }} LR3 packed64 ;;
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
scalar_ready:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ;;
row:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    INC LR2 1 ;;
element:
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ;;
    ADDBI LRD4 1 ; ADDBI LRD6 1 ; INC LR3 1 ;;
    INC LR8 1 ;;
    BEQ LR8 LR14 flush_full ;;
after_full:
    BEQ LR3 {{ cr.width }} row_end ;;
    BEQ LR3 LR14 next_chunk ;;
    B element ;;
next_chunk:
    SET LR4 CR0 ; SET LR5 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    INC LR2 1 ;;
    B element ;;
flush_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    B after_full ;;
row_end:
    INC LR9 1 ; INC LR10 1 ; INC LR11 1 ;;
    BEQ LR10 LR15 flush_group ;;
    BEQ LR9 {{ cr.height }} flush_group ;;
next_row:
    BLT.S LR11 {{ cr.groups }} row ;;
    HALT ;;
flush_group:
    SET LR10 CR0 ;;
    BEQ LR8 CR0 group_done ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
group_done:
    BNE LR9 {{ cr.height }} next_row ;;
    SET LR9 CR0 ; B next_row ;;
packed64:
    DEC LR2 1 ;;
packed_loop:
    SET LR4 LR12 ; SET LR5 LR13 ; SET LR6 LR12 ;;
    SET LR7 LR13 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
    {% for i in range(8) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ;;
    ADDBI LRD4 8 ; ADDBI LRD6 8 ;;
    {% endfor %}
    SET LR4 LR12 ; SET LR5 LR13 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
    {% for i in range(8) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ;;
    ADDBI LRD4 8 ; ADDBI LRD6 8 ;;
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    BLT.S LR1 LR11 packed_loop ;;
    HALT ;;
