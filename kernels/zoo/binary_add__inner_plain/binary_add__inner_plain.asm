{# kept isa:lane-gather: The producer's lane-3 layout is read in place. Output lanes span independent softmax rows so a fully masked half-row does not become an all-zero NX8 block (which decodes as 2^-127). The layout conversion reads one computed row ahead. #}
{% set q = cr.scratch_fmt ~ '.L' %}
{% set one = cr.scratch_fmt ~ '.H' %}
{% set e = cr.exp_fmt ~ '.L' %}
{% macro lut(base) %}
    SUB LR14 LR0 CR1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ base }} LR14 ; INC LR14 1 ;;
{% endfor %}
{% endmacro %}

{% macro prepare(ds) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.bias }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_bias }}.L ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR2 ;;
    INC LR2 1 ;;
{% endmacro %}

{% macro add(ds, first, last) %}
    LD.MULT R0 LR2 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.MAX{{ '.FIRST' if first }} LR0 {{ ds }} {% if last %}; ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.tmp }} LR3{% endif %} ; INC LR2 1 ;;
{% endmacro %}

{% macro exp(ds) %}
    LD.MULT.CYCLIC LR2 {{ cr.tmp }} LR0 ;;
    MULT.EE LR13 {{ cr.log2e }} 0 LR0 {{ ds }} {{ q }} ; ACC.SUB.FIRST ;;
    MULT.RC.VE LR0 {{ cr.log2e }} 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ e }} {{ cr.tmp }} LR2 ;;
    INC LR2 1 ;;
{% endmacro %}

{% macro sum(ds, first, last) %}
    LD.MULT R0 LR2 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ e }} ; AGG.SUM{{ '.FIRST' if first }} LR0 {{ ds }} {% if last %}; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ e }} {{ cr.tmp }} LR3{% endif %} ; INC LR2 1 ;;
{% endmacro %}

{% macro output(ds) %}
    LD.MULT.CYCLIC LR2 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ e }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ e }} {{ cr.tilebuf }} LR4 ; INC LR4 1 ; INC LR2 1 ;;
{% endmacro %}

{% macro pass(op) %}
    SET LR2 CR0 ;;
{% set n = (s1_n + 127) // 128 %}
{% if n <= 32 %}
{% for i in range(n) %}
{% set ds = cr.width ~ ('.H' if i == n - 1 else '.L') %}
{% if op in [add, sum] %}{{ op(ds, i == 0, i == n - 1) }}{% else %}{{ op(ds) }}{% endif %}
{% endfor %}
{% else %}
{% if op in [add, sum] %}{{ op(cr.width ~ '.L', true, false) }}{% endif %}
{{ op.name }}_blocks:
{% if op in [add, sum] %}{{ op(cr.width ~ '.L', false, false) }}{% else %}{{ op(cr.width ~ '.L') }}{% endif %}
    BLT.S LR2 LR12 {{ op.name }}_blocks ;;
{% if op in [add, sum] %}{{ op(cr.width ~ '.H', false, true) }}{% else %}{{ op(cr.width ~ '.H') }}{% endif %}
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR13 CR0 ;;
    SET LR6 CR0 ; SET LR10 CR0 ; ADD LR3 LR12 CR1 ;;
    INC LR13 128 ;;
tile:
    SUB LR4 LR0 CR1 ; SET LR5 CR0 ;;
row:
    {{ pass(prepare) }}
    {{ pass(add) }}
    {{ lut(cr.lut_exp2) }}
    LD.MULT R1 LR3 {{ cr.tmp }} ;;
    {{ pass(exp) }}
    {{ lut(cr.lut_reciprocal) }}
    {{ pass(sum) }}
    LD.MULT R1 LR3 {{ cr.tmp }} ;;
    {{ pass(output) }}
    DEC LR15 1 ; INC LR5 1 ;;
    BLT.S LR5 LR9 row ;;
    SET LR7 LR6 ; SET LR5 CR0 ; SET LR4 LR9 ;;
    DEC LR4 2 ;;
chunk:
    SET LR8 CR0 ;;
column:
    SET LR2 LR5 ; SUB LR14 LR0 CR1 ;;
    LD.MULT R0 LR2 {{ cr.tilebuf }} ;;
gather:
    MULT.EE LR8 CR1 0 LR0 {{ one }} {{ e }} ; AGG.MAX.FIRST LR14 {{ one }} ; ADD LR2 LR2 LR3 ; LD.MULT R0 LR2 {{ cr.tilebuf }} ; INC LR14 1 ;;
    BLT.S LR14 LR4 gather ;;
    MULT.EE LR8 CR1 0 LR0 {{ one }} {{ e }} ; AGG.MAX.FIRST LR14 {{ one }} ; INC LR14 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR8 1 ;;
    ADD LR7 LR7 LR11 ; BLT.S LR8 LR13 column ;;
    INC LR5 1 ;;
    BLT.S LR5 LR3 chunk ;;
    INC LR10 1 ; INC LR6 1 ;;
    BLT.S LR10 LR11 tile ;;
    SUB LR6 LR7 LR11 ; SET LR10 CR0 ;;
    INC LR6 1 ;;
    BGT.S LR15 CR0 tile ;;
    HALT ;;
