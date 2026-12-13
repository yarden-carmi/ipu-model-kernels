{% macro product(coefficient, acc) %}
    MULT.VE LR12 {{ coefficient }} 0 LR12 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.{{ acc }} ;;
{% endmacro %}
    SET LR12 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR12 ;;
    INC LR12 1 ; LD.LUT 1 {{ cr.lut_exp2 }} LR12 ;;
    INC LR12 1 ; LD.LUT 2 {{ cr.lut_exp2 }} LR12 ;;
    INC LR12 1 ; LD.LUT 3 {{ cr.lut_exp2 }} LR12 ;;
    INC LR12 1 ; LD.LUT 4 {{ cr.lut_exp2 }} LR12 ;;
    SET LR12 CR0 ;;
    {{ product('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR12 ;;
    LD.MULT R0 LR12 {{ cr.scalar }} ;;
    {{ product(cr.fp_hi, 'ADD.FIRST') }}
    {{ product(cr.fp_lo, 'SUB') }}
    {{ product(cr.nx_scale, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR12 ;;
    LD.MULT R0 LR12 {{ cr.scalar }} ; SET LR6 CR0 ;;
plane:
    SET LR3 CR0 ;;
pair:
    SET LR7 CR0 ; SET LR5 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ;;
row:
    SET LR4 CR0 ; SET LR13 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR12 ;;
    INC LR1 1 ;;
element:
    MULT.RC.VE LR12 LR12 0 LR12 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; INC LR4 1 ; INC LR5 1 ; INC LR13 1 ;;
    ADDBI LRD8 1 ; ADDBI LRD10 1 ;;
    BEQ LR5 LR14 flush_full ;;
after_flush:
    BEQ LR4 {{ cr.width }} end_row ;;
    BNE LR13 LR14 element ;;
    SET LR13 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR12 ;;
    INC LR1 1 ; B element ;;
flush_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; SET LR5 CR0 ; SET LR10 CR0 ;;
    INC LR2 1 ; SET LR11 CR0 ; B after_flush ;;
end_row:
    INC LR3 1 ; INC LR7 1 ;;
    BEQ LR3 {{ cr.height }} end_plane ;;
    BLT.S LR7 LR15 row ;;
    BEQ LR5 CR0 pair ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tails }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; B pair ;;
end_plane:
    BEQ LR7 CR1 odd_tail ;;
    BEQ LR5 CR0 plane_done ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tails }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; B plane_done ;;
odd_tail:
    BEQ LR5 CR0 odd_padding ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tails }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
odd_padding:
    BEQ LR0 CR0 plane_done ;;
    MULT.VE LR12 CR0 0 LR12 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR7 CR0 ;;
zero_padding:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR7 1 ;;
    BLT.S LR7 LR0 zero_padding ;;
plane_done:
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.planes }} plane ;;
    HALT ;;
