{% set ds = cr.full ~ '.L' %}
{% set q = cr.working ~ '.L' %}
{% set tiles = s0_n // 128 %}
{# The tile's accumulator starts with the residual. The weight load is one MAC ahead. #}
{% macro mac(extra='', prefetch=true) %}
    MULT.RC.VE LR0 LR9 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR9 1{% if prefetch %} ; LD.MULT.CYCLIC LR4 {{ cr.weight }} LR0 ; INC LR4 1{% endif %}{{ extra }} ;;
{% endmacro %}
{% for i in range(5) %}
    {% if i %}INC LR6 1 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR0 ; SET LR12 CR0 ; SET LR11 CR0 ;;
    DEC LR12 1 ; INC LR11 125 ; SET LR14 CR0 ;;
    INC LR14 {{ tiles }} ;;
row:
    SET LR3 CR0 ; SET LR4 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.weight }} LR0 ;;
tile:
    SET LR7 LR1 ; SET LR8 CR0 ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR9 LR12 ; INC LR8 {{ s0_k // 128 }}{% if s0_k >= 128 %} ; B lane{% endif %} ;;
{% if s0_k >= 128 %}
chunk:
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR9 LR12 ; INC LR7 1 ;;
lane:
    {{ mac(' ; BLT.S LR9 LR11 lane') }}
    {{ mac(' ; DEC LR8 1 ; BNE LR8 CR1 chunk') }}
{% endif %}
{% if s0_k % 128 %}
{% if s0_k >= 128 %}
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR9 LR12 ; INC LR7 1 ;;
{% endif %}
    SET LR8 CR0 ;;
    INC LR8 {{ (s0_k % 128) - 1 }} ;;
{% if s0_k % 128 > 1 %}
tail:
    {{ mac(' ; DEC LR8 1 ; BNE LR8 CR1 tail') }}
{% endif %}
    {{ mac() }}
{% endif %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR3 ;;
    INC LR3 1 ; INC LR2 1 ;;
    BLT.S LR3 LR14 tile ;;

{# Reduce one token's post-add tiles, then keep its inverse RMS in cyclic slot 1. #}
    SET LR3 CR0 ; SET LR10 CR0 ; SET LR7 CR0 ;;
    INC LR7 128 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR7 ;;
    MULT.RC.VS LR7 0 LR0 {{ ds }} {{ q }} ; AGG.SUM.FIRST LR0 {{ ds }} ; INC LR3 1 ;;
{% for i in range(1, tiles) %}
    LD.MULT.CYCLIC LR3 {{ cr.tmp }} LR7 ;;
    MULT.RC.VS LR7 0 LR0 {{ ds }} {{ q }} ; AGG.SUM LR0 {{ ds }} ; INC LR3 1 ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR14 ; LD.MULT.CYCLIC LR0 {{ cr.norm }} LR7 ;;
    LD.MULT R0 LR14 {{ cr.tmp }} ; INC LR10 1 ;;
    MULT.RC.VE LR7 LR0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR10 {{ cr.norm }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_norm }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE rsqrt {{ ds }} {{ q }} {{ cr.tmp }} LR14 ;;
    LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR7 ; SET LR3 CR0 ;;
normalize:
    LD.MULT R0 LR3 {{ cr.tmp }} ;;
    MULT.RC.VV LR7 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_gamma }}.L {{ cr.tmp }} LR14 ;;
    SET LR10 LR7 ;;
    INC LR10 128 ;;
    LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR10 ;;
    LD.MULT R0 LR3 {{ cr.gamma }} ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ ds }} {{ cr.qf_gamma }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR3 1 ; INC LR5 1 ;;
    BLT.S LR3 LR14 normalize ;;
{% for i in range((in0_d2 + 127) // 128 // 32) %}
    INC LR1 32 ;;
{% endfor %}
    INC LR1 {{ ((in0_d2 + 127) // 128) % 32 }} ; BLT.S LR5 LR15 row ;;
    HALT ;;
