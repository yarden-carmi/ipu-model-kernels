{% set full = cr.ds_dot ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qb = cr.qf_bias ~ '.L' %}
{% set qs = cr.shift_qf ~ '.H' %}
{% set qdist = cr.shift_qf ~ '.L' %}
{% set qe = cr.soft ~ '.L' %}
{% set one = cr.soft ~ '.H' %}
{% macro lut(base) %}
    SET LR12 CR0 ;;
    DEC LR12 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ base }} LR12 ; INC LR12 1 ;;
{% endfor %}
{% endmacro %}
{% macro dot(next, branch=false) %}
    MULT.RC.VV LR4 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR9 {{ cr.ds_dot }}.H ; INC LR9 1 {% if next %}; ADD LR8 LR8 {{ cr.steps }}.L ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0{% endif %}{% if branch %} ; BLT.S LR9 LR15 dot_loop{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR11 CR0 ;;
    INC LR1 128 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SET LR3 {{ cr.steps }}.H ; SET LR5 CR0 ; SET LR15 CR0 ;;
    INC LR15 {{ s0_n - 10 }} ; INC LR5 {{ out0_d1 }} ;;
head:
    SET LR6 LR2 ; SET LR7 CR0 ; SET LR10 CR0 ;;
    INC LR7 {{ s0_m }} ;;
query:
    BEQ LR4 CR0 aligned ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR1 ;;
    MULT.RC.VE LR4 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ; B row ;;
aligned:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
row:
    SET LR8 LR3 ; SET LR9 CR0 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    DEC LR9 1 ;;
dot_loop:
{% for i in range(8) %}
    {{ dot(true, loop.last) }}
{% endfor %}
{% for i in range(8) %}
    {{ dot(not loop.last) }}
{% endfor %}
    {{ lut(cr.lut_exp2) }}
    LD.MULT R0 LR10 {{ cr.bias }} ;;
    SET LR14 LR10 ; MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qb }} ; ACC.ADD ;;
    INC LR14 {{ s0_m }} ; LD.MULT R0 LR14 {{ cr.bias }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qb }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ qb }} {{ cr.tmp }} LR0 ;;
    SET LR13 CR1 ; LD.MULT R0 LR0 {{ cr.tmp }} ;;
    # Preserve low bits before centering; bound the final correction so
    # coarse max estimates on very large rows cannot zero every exponent.
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qb }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ qs }} {{ cr.tmp }} LR13 ;;
    SET LR12 CR0 ; LD.MULT R1 LR13 {{ cr.tmp }} ;;
    INC LR12 4 ; MULT.VE LR1 CR1 0 LR0 {{ full }} {{ qs }} ; ACC.SUB ;;
    SET LR14 CR0 ;;
    INC LR14 {{ s0_m }} ;;
    INC LR14 {{ s0_m }} ; LD.MULT.CYCLIC LR14 {{ cr.bias }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qb }} ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ full }} {{ qs }} {{ cr.tmp }} LR12 ;;
    LD.MULT R1 LR12 {{ cr.tmp }} ;;
    MULT.VE LR1 CR1 0 LR0 {{ full }} {{ qs }} ; ACC.SUB.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qb }} ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ full }} {{ qs }} {{ cr.tmp }} LR12 ;;
    SET LR14 CR0 ;;
    INC LR14 2 ; MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qb }} ; AGG.MAX.FIRST LR0 {{ full }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ qb }} {{ cr.tmp }} LR14 ;;
    LD.MULT R1 LR14 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qb }} ; ACC.ADD.FIRST ; LD.MULT R0 LR13 {{ cr.tmp }} ;;
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ qb }} ; ACC.SUB ;;
    INC LR14 1 ; MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qs }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ qs }} {{ cr.tmp }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qs }} ; AGG.MAX.FIRST LR0 {{ full }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ qs }} {{ cr.tmp }} LR14 ;;
    LD.MULT R1 LR14 {{ cr.tmp }} ;;
    DEC LR14 1 ; MULT.EE LR1 CR1 0 LR0 {{ full }} {{ qs }} ; ACC.ADD.FIRST ; LD.MULT R1 LR14 {{ cr.tmp }} ;;
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ qb }} ; ACC.ADD ; LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qb }} ; ACC.SUB ; LD.MULT R0 LR13 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qs }} ; ACC.SUB ; LD.MULT R0 LR12 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qs }} ; ACC.ADD ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qs }} ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ full }} {{ qs }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qs }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ qdist }} {{ cr.tmp }} LR13 ;;
    MULT.VE LR0 {{ cr.scale }} 0 LR0 {{ full }} {{ qs }} ; ACC.SUB.FIRST ; LD.MULT R0 LR13 {{ cr.tmp }} ;;
    MULT.VE LR0 {{ cr.scale }} 0 LR0 {{ full }} {{ qdist }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ qe }} {{ cr.tmp }} LR0 ;;
    {{ lut(cr.lut_reciprocal) }}
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qe }} ; AGG.SUM.FIRST LR0 {{ full }} ; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ qe }} {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ full }} {{ qe }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ;;
    INC LR11 1 ; INC LR10 1 ; ADD LR6 LR6 {{ cr.steps }}.L ;;
    DEC LR7 1 ; BNE LR7 CR1 query ;;
    INC LR4 {{ s0_k }} ; DEC LR5 1 ; BEQ LR5 CR1 finish ;;
    BLT.S LR4 LR1 head ;;
    DEC LR4 128 ; INC LR2 1 ; INC LR3 1 ; B head ;;
finish:
    HALT ;;
