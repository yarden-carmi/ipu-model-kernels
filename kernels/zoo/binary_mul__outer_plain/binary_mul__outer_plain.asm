    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR15 CR0 ;;
batch:
    SET LR1 CR0 ; SET LR12 LR15 ;;
channel:
    SET LR11 LR1 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC.MODP2 LR11 CR0 7 ;;
    ADDB LRD4 LR11 ; SET LR14 LR12 ; SET LR9 CR0 ;;
    SUB LR14 LR14 {{ cr.blocks }} ;;
    SET LR3 LR12 ;;
    {% if in0_d1 > 128 %}
    {# channel block is obtained by advancing at each lane wrap #}
    {% endif %}
    LD.MULT R0 LR3 {{ cr.in1 }} ;;
{% macro gather(label, count, limit, ds, n) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR1 ;;
    INC LR8 1 ;;
    LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR0 ; ADD LR14 LR14 {{ cr.blocks }} ;;
{% if n > 1 %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR0 ; ADD LR14 LR14 {{ cr.blocks }} ;;
{% if n > 2 %}
{{ label }}:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR0 ; ADD LR14 LR14 {{ cr.blocks }} ; ADDBI LRD6 1 ; INC LR8 1 ; BLT.S LR8 {{ limit }} {{ label }} ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDBI LRD6 1 ;;
{% else %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
{% set p = [in0_d2, [1, 128 // in0_d3] | max] | min %}
{% if in0_d2 // p > 0 %}
    SET LR9 CR1 ;;
group:
    {{ gather('pixel', cr.paircounts ~ '.L', cr.pairlimits ~ '.L', cr.pairds ~ '.L', p * in0_d3) }}
    INC LR9 1 ; BLT.S LR9 {{ cr.fullgroups }} group ;;
{% endif %}
{% if in0_d2 % p %}
    {{ gather('tail_pixel', cr.paircounts ~ '.H', cr.pairlimits ~ '.H', cr.pairds ~ '.H', (in0_d2 % p) * in0_d3) }}
{% endif %}
    INC LR1 1 ;;
    SET LR11 LR1 ;;
    INC.MODP2 LR11 CR0 7 ;;
    BNE LR11 CR0 no_wrap ;;
    INC LR12 1 ;;
no_wrap:
    BLT.S LR1 {{ cr.channels }} channel ;;
    HALT ;;
