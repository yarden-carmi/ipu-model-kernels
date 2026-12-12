{% set full = cr.widths ~ '.L' %}
{% set tail = cr.widths ~ '.H' %}
{% set logit = cr.work_qf ~ '.L' %}
{% set weight = cr.work_qf ~ '.H' %}
{% set one = cr.scalar ~ '.L' %}
{% set plane = 4 * ((s0_n + 127) // 128) %}
{# Four signed e1 digits retain the FP32 distinctions between large scores;
   the fifth plane holds positive scores for lower-bound max refinement. #}
{% macro split(ds) %}
    SET LR9 LR7 ;;
{% for digit in range(3) %}
    LD.MULT.CYCLIC LR9 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ logit }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ logit }} {{ cr.work }} LR9 ; ADD LR9 LR9 LR12 ;;
{% endfor %}
{% endmacro %}
{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR9 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro lut(base) %}
    SET LR15 CR0 ;;
    DEC LR15 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ base }} LR15 ; INC LR15 1 ;;
{% endfor %}
{% endmacro %}
{% macro pass(tag, op) %}
    SET LR7 CR0 ; SET LR10 LR12 ;;
    DEC LR10 2 ; BEQ LR10 CR1 {{ tag }}_tail ;;
{{ tag }}_full:
    {{ op(full, false) }}
    INC LR7 1 ; BLT.S LR7 LR10 {{ tag }}_full ;;
{{ tag }}_tail:
    {{ op(tail, true) }}
{% endmacro %}
{% macro maximum(ds, last) %}
    LD.MULT R0 LR7 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ logit }} ; AGG.MAX LR0 {{ ds }} {% if last %}; ACTIVATE.QUANTIZE identity {{ one }} {{ logit }} {{ cr.work }} LR8 {% endif %};;
{% endmacro %}
{% macro parts(ds, scale) %}
    SET LR9 LR7 ; LD.MULT.CYCLIC LR9 {{ cr.work }} LR0 ;;
{% for digit in range(4) %}
    MULT.RC.VE LR0 {{ scale }} 0 LR0 {{ ds }} {{ logit }} ; ACC.ADD {% if not loop.last %}; LD.MULT.CYCLIC LR9 {{ cr.work }} LR0 ; ADD LR9 LR9 LR12 {% endif %};;
{% endfor %}
{% endmacro %}
{% macro center(ds, seed) %}
{% if seed %}
    MULT.EE LR0 CR1 0 LR0 {{ ds }} {{ logit }} ; ACC.ADD.FIRST ;;
    MULT.EE LR0 CR1 0 LR0 {{ ds }} {{ logit }} ; ACC.ADD ;;
{% else %}
    MULT.EE LR0 {{ cr.lower_factor }} 0 LR0 {{ ds }} {{ logit }} ; ACC.SUB.FIRST ;;
{% endif %}
    {{ parts(ds, 'CR1') }}
    MULT.EE LR15 {{ cr.floor }} 0 LR0 {{ ds }} {{ logit }} ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ logit }} {{ cr.work }} LR7 ;;
    SET LR9 LR7 ;;
    INC LR9 {{ plane }} ;;
    ACTIVATE.QUANTIZE relu {{ ds }} {{ logit }} {{ cr.work }} LR9 ;;
    {{ split(ds) }}
{% endmacro %}
{% macro initial_center(ds, last) %}{{ center(ds, true) }}{% endmacro %}
{% macro refine_center(ds, last) %}{{ center(ds, false) }}{% endmacro %}
{% macro posmax(ds, last) %}
    SET LR9 LR7 ;;
    INC LR9 {{ plane }} ; LD.MULT R0 LR9 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ logit }} ; AGG.MAX LR0 {{ ds }} {% if last %}; ACTIVATE.QUANTIZE identity {{ one }} {{ logit }} {{ cr.work }} LR8 {% endif %};;
{% endmacro %}
{% macro exponent(ds, last) %}
    MULT.EE LR15 {{ cr.exp_scale }} 0 LR0 {{ ds }} {{ logit }} ; ACC.SUB.FIRST ;;
    {{ parts(ds, cr.exp_scale) }}
    ACTIVATE.QUANTIZE exp2 {{ ds }} {{ weight }} {{ cr.work }} LR7 ;;
{% endmacro %}
{% macro sum_weight(ds, last) %}
    LD.MULT.CYCLIC LR7 {{ cr.work }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ ds }} {{ weight }} ; AGG.SUM LR0 {{ ds }} {% if last %}; ACTIVATE.QUANTIZE rsqrt {{ one }} {{ weight }} {{ cr.work }} LR12 {% endif %};;
{% endmacro %}
{% macro normalize(ds, last) %}
    LD.MULT.CYCLIC LR7 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 LR15 0 LR0 {{ ds }} {{ weight }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ weight }} {{ cr.work }} LR7 ;;
    LD.MULT.CYCLIC LR7 {{ cr.work }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ ds }} {{ weight }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR15 CR0 ;;
    DEC LR4 1 ;;
    {{ lut(cr.lut_exp2) }}
    ADD LR8 LR12 LR12 ; INC LR15 124 ;;
    ADD LR8 LR8 LR8 ;;
    ADD LR8 LR8 LR12 ;;
    INC LR8 1 ;;
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ logit }} {{ cr.work }} LR8 ;;
head:
    SET LR5 LR1 ; SET LR6 LR14 ;;
query:
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR7 CR0 ;;
tile:
    ADD LR8 LR3 LR7 ; SET LR9 LR2 ; SET LR10 LR2 ;;
    SUB LR8 LR8 LR12 ; DEC LR9 1 ; INC LR10 {{ s0_k - 3 }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; ADD LR8 LR8 LR12 ;;
    {{ mac(true) }} LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; ADD LR8 LR8 LR12 ; INC LR9 1 ;;
reduce:
    {{ mac() }} LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; ADD LR8 LR8 LR12 ; INC LR9 1 ; BLT.S LR9 LR10 reduce ;;
    SUB LR10 LR12 CR1 ;;
    BEQ LR7 LR10 tile_tail ;;
    {{ mac() }} ACTIVATE.QUANTIZE identity {{ full }} {{ logit }} {{ cr.work }} LR7 ; INC LR9 1 ;;
    {{ split(full) }}
    INC LR7 1 ; B tile ;;
tile_tail:
    {{ mac() }} ACTIVATE.QUANTIZE identity {{ tail }} {{ logit }} {{ cr.work }} LR7 ; INC LR9 1 ;;
    {{ split(tail) }}

    BNE LR6 CR1 keep_head ;;
    ADD LR3 LR8 CR1 ;;
keep_head:
    ADD LR10 LR12 LR12 ;;
    ADD LR10 LR10 LR10 ;;
    ADD LR8 LR10 LR12 ;;
    ADD LR9 LR8 CR1 ;;
    LD.MULT R1 LR9 {{ cr.work }} ;;

    # Seed a lower bound with twice the negative part of the coarse maximum.
    LD.MULT R0 LR0 {{ cr.work }} ; BEQ LR12 CR1 seed_tail ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ logit }} ; AGG.MAX.FIRST LR0 {{ full }} ; B seed_all ;;
seed_tail:
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ logit }} ; AGG.MAX.FIRST LR0 {{ tail }} ;;
seed_all:
    {{ pass('maximum', maximum) }}
    LD.MULT R0 LR8 {{ cr.work }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ logit }} ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE relu {{ one }} {{ logit }} {{ cr.work }} LR8 ;;
    LD.MULT R0 LR8 {{ cr.work }} ;;
    {{ pass('initial', initial_center) }}
    SET LR14 CR0 ;;
    INC LR14 13 ;;
refine:
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ logit }} ; ACC.ADD.FIRST ;;
    {{ pass('posmax', posmax) }}
    LD.MULT R0 LR8 {{ cr.work }} ;;
    {{ pass('refine', refine_center) }}
    DEC LR14 1 ; BNE LR14 CR1 refine ;;
    {{ lut(cr.lut_exp2) }}
    ADD LR9 LR8 CR1 ;;
    LD.MULT R1 LR9 {{ cr.work }} ;;
    INC LR15 124 ;;
    {{ pass('exponent', exponent) }}
    {{ lut(cr.lut_rsqrt) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ weight }} ; ACC.ADD.FIRST ;;
    {{ pass('sum', sum_weight) }}
    LD.MULT R1 LR12 {{ cr.work }} ; INC LR15 124 ;;
    {{ pass('normalize', normalize) }}
    ADD LR5 LR5 LR13 ; DEC LR6 1 ; BNE LR6 CR1 query ;;

    DEC LR11 1 ; BEQ LR11 CR1 done ;;
    SET LR14 CR0 ; INC LR2 {{ s0_k }} ; SET LR10 CR0 ;;
    INC LR14 {{ s0_m }} ;;
    INC LR10 128 ;;
    BLT.S LR2 LR10 head ;;
    SUB LR2 LR2 LR10 ; INC LR1 1 ; B head ;;
done:
    HALT ;;
