{% set full = cr.widths ~ '.L' %}
{% set tail = cr.widths ~ '.H' %}
{% set qlog = cr.qf_out0 ~ '.L' %}
{% set qexp = cr.work_qf ~ '.L' %}
{% set tiles = cr.steps ~ '.H' %}
{% macro mac(first, more) %}
    MULT.RC.VE LR0 LR10 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; INC LR10 1{% if more %} ; ADD LR9 LR9 {{ tiles }} ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0{% endif %} ;;
{% endmacro %}
{% macro lut(table) %}
    SUB LR9 LR0 CR1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR9 ; INC LR9 1 ;;
{% endfor %}
{% endmacro %}
{# All passes share the same row-sized buffer, with one extra scalar row. #}
{% macro sweep(tag, body) %}
    SET LR13 CR0 ; SET LR12 {{ tiles }} ;;
    DEC LR12 2 ; BEQ LR12 CR1 {{ tag }}_tail ;;
{{ tag }}_full:
    {{ body(full, false) }}
    INC LR13 1 ; BLT.S LR13 LR12 {{ tag }}_full ;;
{{ tag }}_tail:
    {{ body(tail, true) }}
{% endmacro %}
{% macro maximum(ds,last) %}
    LD.MULT R0 LR13 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qlog }} ; AGG.MAX LR0 {{ ds }} ;;
{% endmacro %}
{% macro exponent(ds,last) %}
    LD.MULT.CYCLIC LR13 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.log_scale }} 0 LR0 {{ full }} {{ qlog }} ; ACC.ADD.FIRST ;;
    MULT.EE LR0 {{ cr.log_scale }} 0 LR0 {{ full }} {{ qlog }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ qexp }} {{ cr.work }} LR13 ;;
{% endmacro %}
{% macro sum(ds,last) %}
    LD.MULT R0 LR13 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qexp }} ; AGG.SUM LR0 {{ ds }} ;;
{% endmacro %}
{% macro normalize(ds,last) %}
    LD.MULT.CYCLIC LR13 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ qexp }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; INC LR14 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SUB LR14 LR0 CR1 ; SET LR11 CR0 ; SET LR4 CR0 ;;
{% for i in range(15) %}
{% set bit = 14-i %}
{% if out0_d0 >= 2 ** (bit+1) %}    ADD LR11 LR11 LR11 ;;{% endif %}
{% if (out0_d0 // (2 ** bit)) % 2 %}    INC LR11 1 ;;{% endif %}
{% endfor %}
group:
    SET LR5 {{ cr.sizes }}.H ;;
head:
    SET LR6 LR2 ; SET LR7 {{ cr.sizes }}.L ;;
row:
    LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR8 CR0 ; SUB LR13 LR0 CR1 ;;
tile:
    ADD LR9 LR4 LR8 ; SUB LR10 LR3 CR1 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
{% for block in range(s0_k // 8) %}
{% for i in range(8) %}{{ mac(block == 0 and loop.first, block != s0_k // 8 - 1 or not loop.last) }}{% endfor %}
{% endfor %}
    INC LR8 1 ;;
    BEQ LR8 {{ tiles }} logits_tail ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qlog }} {{ cr.work }} LR13 ; INC LR13 1 ; B tile ;;
logits_tail:
    ACTIVATE.QUANTIZE identity {{ tail }} {{ qlog }} {{ cr.work }} LR13 ; INC LR13 1 ;;
    INC LR9 1 ;;
    SET LR10 LR9 ;;
    {# Seed the maximum with an actual logit (not zero). #}
    LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qlog }} ; AGG.MAX.FIRST LR0 {{ cr.one }}.L ;;
    {{ sweep('max', maximum) }}
    SET LR13 {{ tiles }} ;;
    ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ qlog }} {{ cr.work }} LR13 ;;
    LD.MULT R0 LR13 {{ cr.work }} ;;
    {{ lut(cr.lut_exp2) }}
    {{ sweep('exp', exponent) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qexp }} ; ACC.ADD.FIRST ;;
    {{ sweep('sum', sum) }}
    {{ lut(cr.lut_reciprocal) }}
    SET LR13 {{ tiles }} ;;
    ACTIVATE.QUANTIZE reciprocal {{ cr.one }}.L {{ qexp }} {{ cr.work }} LR13 ;;
    LD.MULT R0 LR13 {{ cr.work }} ;;
    {{ sweep('norm', normalize) }}
    ADD LR6 LR6 {{ cr.steps }}.L ; DEC LR7 1 ; BNE LR7 CR1 row ;;
    SET LR4 LR10 ; SET LR9 CR0 ;;
    INC LR9 {{ s0_k }} ;;
    INC.MODP2 LR3 LR9 7 ; DEC LR5 1 ;;
    BNE LR3 CR0 head_advanced ;;
    INC LR2 1 ;;
head_advanced:
    BNE LR5 CR0 head ;;
    ADD LR2 LR2 LR1 ; ADD LR4 LR4 LR15 ; SET LR3 CR0 ;;
    DEC LR11 1 ; BNE LR11 CR1 group ;;
    HALT ;;
