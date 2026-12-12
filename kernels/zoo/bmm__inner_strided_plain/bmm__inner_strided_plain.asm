{% set tiles = (s0_n + 127) // 128 %}
{% set fmt = cr.scratch_fmt ~ '.L' %}
{% set one = cr.scratch_fmt ~ '.H' %}
{% set u = cr.exp_fmt ~ '.L' %}
{% set full = cr.width ~ '.L' %}
{% macro width(i) %}{{ cr.width }}.{{ 'H' if i == tiles-1 else 'L' }}{% endmacro %}
{% macro lut(table) %}
    SUB LR14 LR0 CR1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR14 ; INC LR14 1 ;;
{% endfor %}
{% endmacro %}
{# kept isa:scratch-roundtrip: a single NX8 logit row loses distinctions
   between large neighboring scores. Store residuals to retain those
   distinctions while the accumulator reduces across all token tiles. #}
{% macro split(ds) %}
{% for j in range(4) %}
    LD.MULT R0 LR7 {{ cr.logits }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ fmt }} ; ACC.SUB ; ADD LR7 LR7 LR10 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ fmt }} {{ cr.logits }} LR7 ;;
{% endfor %}
{% endmacro %}
{% macro max_high() %}
    LD.MULT R0 LR0 {{ cr.logits }} ; SET LR8 CR0 ;;
{% for i in range(tiles) %}
    MULT.VE LR0 CR1 0 LR0 {{ width(i) }} {{ fmt }} ; AGG.MAX{{ '.FIRST' if i == 0 else '' }} LR0 {{ width(i) }} ; {% if i+1 < tiles %} INC LR8 1 ; LD.MULT R0 LR8 {{ cr.logits }} {% else %} ACTIVATE.QUANTIZE identity {{ one }} {{ fmt }} {{ cr.logits }} LR3 {% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro shifted(ds, scale, offset) %}
    MULT.EE LR13 {{ offset }} 0 LR0 {{ full }} {{ fmt }} ; ACC.SUB.FIRST ; LD.MULT R0 LR8 {{ cr.logits }} ; SET LR7 LR8 ;;
{% for j in range(5) %}
    MULT.VE LR0 {{ scale }} 0 LR0 {{ ds }} {{ fmt }} ; ACC.ADD {% if not loop.last %}; ADD LR7 LR7 LR10 ; LD.MULT R0 LR7 {{ cr.logits }}{% endif %} ;;
{% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SUB LR12 LR0 CR1 ; SET LR13 CR0 ;;
    INC LR13 128 ;;
head:
    SET LR6 LR5 ;;
query:
    LD.MULT R1 LR1 {{ cr.in0 }} ; SET LR7 LR4 ; SUB LR8 LR0 CR1 ;;
{% for i in range(tiles) %}
    # Both BMM operands share a QF; R1 holds the query for all token tiles.
    ADD LR3 LR2 LR13 ; SET LR14 CR0 ;;
    LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; DEC LR3 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR7 LR7 LR10 ; LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; INC LR3 1 ; INC LR14 1 ;;
dot_{{ i }}:
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR7 LR7 LR10 ; LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; INC LR3 1 ; INC LR14 1 ; BLT.S LR14 LR9 dot_{{ i }} ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ width(i) }} {{ fmt }} {{ cr.logits }} LR8 ; INC LR3 1 ; INC LR4 1 ; INC LR8 1 ;;
    SET LR7 LR8 ;;
    {{ split(width(i)) }}
{% if i+1 < tiles %}
    SET LR7 LR4 ;;
{% endif %}
{% endfor %}

    ADD LR3 LR10 LR10 ;;
    ADD LR3 LR3 LR3 ;;
    ADD LR3 LR3 LR10 ;;
    {{ lut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ fmt }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ fmt }} {{ cr.logits }} LR3 ;;
    LD.MULT.CYCLIC LR3 {{ cr.logits }} LR13 ; SET LR14 CR0 ;;
    INC LR14 10 ;;
recenter:
    {{ max_high() }}
    LD.MULT R1 LR3 {{ cr.logits }} ; SET LR8 CR0 ;;
{% macro center_tile(ds) %}
    {{ shifted(ds, 'CR1', cr.discount) }}
    MULT.RC.VE LR13 {{ cr.floor }} 0 LR0 {{ full }} {{ fmt }} ; ACC.MAX ; SET LR7 LR8 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ fmt }} {{ cr.logits }} LR8 ;;
    {{ split(ds) }}
{% endmacro %}
{% if tiles > 1 %}
    SUB LR3 LR10 CR1 ;;
center_full:
    {{ center_tile(full) }}
    INC LR8 1 ;;
    BLT.S LR8 LR3 center_full ;;
{% endif %}
    {{ center_tile(width(tiles-1)) }}
    ADD LR3 LR10 LR10 ; DEC LR14 1 ;;
    ADD LR3 LR3 LR3 ;;
    ADD LR3 LR3 LR10 ; BGT.S LR14 CR0 recenter ;;
    {{ max_high() }}
    {{ lut(cr.lut_exp2) }}
    # log_scale approximates log2(e)/2. Scalar multiplication by 1 is a no-op. Store
    # sqrt(exp(score-max)) so the final product can underflow correctly.
    SET LR8 CR0 ; LD.MULT R1 LR3 {{ cr.logits }} ;;
{% for i in range(tiles) %}
    {{ shifted(width(i), cr.log_scale, cr.log_scale) }}
    MULT.RC.VE LR13 {{ cr.discount }} 0 LR0 {{ full }} {{ fmt }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ width(i) }} {{ u }} {{ cr.logits }} LR8 ;;
    INC LR8 1 ;;
{% endfor %}
    {{ lut(cr.lut_reciprocal) }}
    # Sum the squared roots across all tiles to obtain one denominator.
    LD.MULT.CYCLIC LR0 {{ cr.logits }} LR0 ; SET LR8 CR0 ;;
{% for i in range(tiles) %}
    MULT.RC.VS LR0 0 LR0 {{ width(i) }} {{ u }} ; AGG.SUM{{ '.FIRST' if i == 0 else '' }} LR0 {{ width(i) }} ; {% if i+1 < tiles %} INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.logits }} LR0 {% else %} ACTIVATE.QUANTIZE reciprocal {{ one }} {{ u }} {{ cr.logits }} LR3 {% endif %} ;;
{% endfor %}
    SET LR8 CR0 ; LD.MULT R1 LR3 {{ cr.logits }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.logits }} LR0 ; SET LR7 LR10 ;;
{% for i in range(tiles) %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ width(i) }} {{ u }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ width(i) }} {{ u }} {{ cr.logits }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.logits }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ width(i) }} {{ u }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ width(i) }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 {% if i+1 < tiles %} ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.logits }} LR0 {% endif %} ; INC LR12 1 ;;
{% endfor %}
    INC LR2 {{ s0_k }} ;;
    BLT.S LR2 LR13 advance_query ;;
    SET LR2 CR0 ; INC LR1 1 ;;
advance_query:
    DEC LR6 1 ; BGT.S LR6 CR1 same_head ;;
    ADD LR4 LR4 LR11 ; DEC LR15 1 ; BGT.S LR15 CR1 head ;;
    B finished ;;
same_head:
    SUB LR4 LR4 LR10 ; B query ;;
finished:
    HALT ;;
