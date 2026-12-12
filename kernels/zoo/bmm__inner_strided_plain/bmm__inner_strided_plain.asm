{% set tiles = (s0_n + 127) // 128 %}
{% set fmt = cr.scratch_fmt ~ '.L' %}
{% set one = cr.scratch_fmt ~ '.H' %}
{% set full = cr.width ~ '.L' %}
{% macro width(i) %}{{ cr.width }}.{{ 'H' if i == tiles-1 else 'L' }}{% endmacro %}
{% macro lut(table) %}
    SUB LR14 LR0 CR1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR14 ; INC LR14 1 ;;
{% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SUB LR12 LR0 CR1 ; SET LR13 CR0 ;;
    INC LR13 128 ; SET LR6 CR0 ;;
    INC LR6 127 ;;
head:
    LD.MULT R1 LR1 {{ cr.in0 }} ; SET LR7 LR4 ; SUB LR8 LR0 CR1 ;;
{% for i in range(tiles) %}
    # Both BMM operands share a QF; R1 holds the query for all token tiles.
    LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; ADD LR3 LR2 LR6 ; SET LR14 CR0 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR7 LR7 LR10 ; LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; INC LR3 1 ; INC LR14 1 ;;
dot_{{ i }}:
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR7 LR7 LR10 ; LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; INC LR3 1 ; INC LR14 1 ; BLT.S LR14 LR9 dot_{{ i }} ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ width(i) }} {{ fmt }} {{ cr.logits }} LR8 ; INC LR3 1 ; INC LR4 1 ; INC LR8 1 ;;
{% if i+1 < tiles %}
    SET LR7 LR4 ;;
{% endif %}
{% endfor %}

    # Reduce a row-wide maximum before exponentiation.
    LD.MULT R0 LR0 {{ cr.logits }} ; SET LR8 CR0 ;;
{% for i in range(tiles) %}
    MULT.VE LR0 CR1 0 LR0 {{ width(i) }} {{ fmt }} ; AGG.MAX{{ '.FIRST' if i == 0 else '' }} LR0 {{ width(i) }} ; {% if i+1 < tiles %} INC LR8 1 ; LD.MULT R0 LR8 {{ cr.logits }} {% else %} ACTIVATE.QUANTIZE identity {{ one }} {{ fmt }} {{ cr.scalar }} LR0 {% endif %} ;;
{% endfor %}
    {{ lut(cr.lut_exp2) }}
    # log_scale includes the attention scale and a factor of 1/2. Store
    # sqrt(exp(score-max)) so the final product can underflow correctly.
    SET LR8 CR0 ; SUB LR7 LR0 CR1 ; LD.MULT R1 LR0 {{ cr.scalar }} ;;
    LD.MULT R0 LR0 {{ cr.logits }} ;;
{% for i in range(tiles) %}
    MULT.EE LR13 {{ cr.log_scale }} 0 LR0 {{ full }} {{ fmt }} ; ACC.SUB.FIRST ;;
    MULT.VE LR0 {{ cr.log_scale }} 0 LR0 {{ width(i) }} {{ fmt }} ; ACC.ADD ; INC LR7 1 ; ACTIVATE.QUANTIZE exp2 {{ width(i) }} {{ fmt }} {{ cr.exps }} LR7 {% if i+1 < tiles %} ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.logits }} {% endif %} ;;
{% endfor %}
    {{ lut(cr.lut_reciprocal) }}
    # Sum the squared roots across all tiles to obtain one denominator.
    LD.MULT.CYCLIC LR0 {{ cr.exps }} LR0 ; SET LR8 CR0 ;;
{% for i in range(tiles) %}
    MULT.RC.VS LR0 0 LR0 {{ width(i) }} {{ fmt }} ; AGG.SUM{{ '.FIRST' if i == 0 else '' }} LR0 {{ width(i) }} ; {% if i+1 < tiles %} INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.exps }} LR0 {% else %} ACTIVATE.QUANTIZE reciprocal {{ one }} {{ fmt }} {{ cr.scalar }} LR0 {% endif %} ;;
{% endfor %}
    SET LR8 CR0 ; LD.MULT R1 LR0 {{ cr.scalar }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.exps }} LR0 ;;
{% for i in range(tiles) %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ width(i) }} {{ fmt }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ width(i) }} {{ fmt }} {{ cr.logits }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.logits }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ width(i) }} {{ fmt }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ width(i) }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 {% if i+1 < tiles %} ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.exps }} LR0 {% endif %} ; INC LR12 1 ;;
{% endfor %}
    ADD LR4 LR4 LR11 ; INC.MODP2 LR2 LR5 7 ;;
    BNE LR2 CR0 next_head ;;
    INC LR1 1 ;;
next_head:
    DEC LR15 1 ; BGT.S LR15 CR1 head ;;
    HALT ;;
