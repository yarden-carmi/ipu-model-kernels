{# The required in1 layout puts pixels, rather than features, in lanes. #}
{% macro chunk(n, mask, label) %}
    SET LR4 CR1 ; SET LR5 CR0 ; LD.MULT R0 LR3 {{ cr.in1 }} ;;
    DEC LR5 1 ;;
{{label}}:
    MULT.EE LR11 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR5 {{ cr.one }}.L ; INC LR5 1 ; INC LR4 1 ; ADD LR3 LR3 {{ cr.groups }} ; LD.MULT R0 LR3 {{ cr.in1 }} ; BLT.S LR4 {{n}} {{label}} ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{mask}} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
    INC LR8 1 ;;
{% endmacro %}
    INC LR7 128 ;;
row:
    SET LR3 LR12 ; SET LR6 CR1 ;;
{% if out0_d2 // 128 %}
full_chunk:
    {{ chunk('LR7', 'CR15.L', 'gather_full') }}
    INC LR6 1 ; BLT.S LR6 {{ cr.blocks }} full_chunk ;;
{% endif %}
{% if out0_d2 % 128 %}
    {{ chunk('LR9', cr.tail ~ '.L', 'gather_tail') }}
{% endif %}
    INC LR10 1 ; INC LR11 1 ; INC LR13 1 ;;
    BEQ LR13 {{ cr.height }} next_batch ;;
    BNE LR11 LR7 row ;;
    SET LR11 CR0 ; INC LR12 1 ; BEQ LR0 CR0 row ;;
next_batch:
    SET LR11 CR0 ; SET LR13 CR0 ; ADD LR14 LR14 {{ cr.batchstep }} ;;
    SET LR12 LR14 ; BLT.S LR10 {{ cr.rows }} row ;;
    HALT ;;
