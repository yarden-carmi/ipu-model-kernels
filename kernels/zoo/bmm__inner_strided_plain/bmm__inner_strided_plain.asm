{% set ds = cr.width ~ '.L' %}
{% macro mac(first=false, slot='LR0') -%}
MULT.RC.VE {{ slot }} LR3 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR10 128 ; INC LR11 128 ; DEC LR7 1 ;;
    INC LR11 128 ; DEC LR12 1 ;;
batch:
    {# Keep the first RHS row resident across every query of this batch. #}
    SET LR4 CR0 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR11 ;;
row:
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR2 LR6 ; SET LR3 LR12 ;;
{% if s0_k > 1 %}
    {{ mac(true, 'LR11') }} LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ; INC LR2 1 ; INC LR3 1 ;;
{% if s0_k > 2 %}
reduce:
    {{ mac() }} LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.last }} reduce ;;
{% endif %}
{% endif %}
    {{ mac(s0_k == 1, 'LR11' if s0_k == 1 else 'LR0') }} ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.dot }} LR0 ; LD.MULT.CYCLIC LR4 {{ cr.bias }} LR10 ; INC LR3 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.dot }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.scale }} 0 LR0 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ ds }} {{ cr.qf_bias }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; ADD LR5 LR5 {{ cr.s0_b }} ; INC LR7 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.last_row }} row ;;
    INC LR8 1 ; INC LR2 1 ;;
    SET LR5 LR8 ; SET LR6 LR2 ; BLT.S LR8 {{ cr.s0_b }} batch ;;
    HALT ;;
