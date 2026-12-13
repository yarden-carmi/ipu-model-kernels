{% set full = cr.ds_full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(coefficient, acc) %}
    MULT.VE LR14 {{ coefficient }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
    SET LR14 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR3 CR0 ; SET LR6 CR0 ;;
{% if const %}
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR6 ; INC LR6 1 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR6 ; INC LR6 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR6 ; INC LR6 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR6 ; INC LR6 1 ;;
    {{ product('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    {{ product(cr.fp_hi, 'ADD.FIRST') }}
    {{ product(cr.fp_lo, 'SUB') }}
    {{ product(cr.nx_scale, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT.CYCLIC LR14 {{ cr.scalar }} LR14 ;;
{% else %}
    LD.MULT.CYCLIC LR14 {{ cr.fp_lo }} LR14 ;;
{% endif %}
plane:
    SET LR2 CR0 ;;
group:
    SET LR10 LR3 ; SET LR5 CR0 ; SET LR7 CR0 ;;
row:
    SET LR4 CR0 ; SET LR6 CR0 ;;
    BEQ {{ cr.tail_single }}.L {{ cr.ds_full }}.L vector_row ;;
element:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR12 CR0 ; SET LR13 CR0 ;;
    ADDB LRD12 LR5 ;;
    MULT.RC.VE LR14 LR4 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD8 LRD12 7 ;;
    INC LR4 1 ; INC LR5 1 ; INC LR6 1 ;;
    BNE LR5 {{ lr.lanes }} not_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; SET LR5 CR0 ;;
not_full:
    BNE LR4 {{ lr.lanes }} not_chunk ;;
    INC LR1 1 ; SET LR4 CR0 ;;
not_chunk:
    BLT.S LR6 {{ lr.width }} element ;;
    BEQ LR4 CR0 aligned ;;
    INC LR1 1 ;;
    B aligned ;;
vector_row:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR1 1 ; INC LR3 1 ; INC LR6 128 ;;
    BLT.S LR6 {{ lr.width }} vector_row ;;
aligned:
    INC LR2 1 ;;
    BEQ LR7 CR1 end_pair ;;
    INC LR7 1 ;;
    BLT.S LR2 {{ cr.height }} row ;;
    B end_group ;;
end_pair:
    INC LR7 1 ;;
end_group:
    BEQ LR5 CR0 no_tail ;;
    BNE LR7 CR1 pair_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_single }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B no_tail ;;
pair_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
no_tail:
    ADD LR10 LR10 {{ cr.group_rows }} ;;
    BEQ LR3 LR10 group_done ;;
    MULT.VE LR14 CR0 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
zero_rows:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail_single }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    BLT.S LR3 LR10 zero_rows ;;
group_done:
    BLT.S LR2 {{ cr.height }} group ;;
    INC LR0 1 ;;
    BLT.S LR0 {{ cr.planes }} plane ;;
    HALT ;;
