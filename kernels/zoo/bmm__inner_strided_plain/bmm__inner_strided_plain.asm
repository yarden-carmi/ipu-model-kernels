{% set tail = cr.dsizes ~ '.L' %}
{% set ds = cr.workds ~ '.H' %}
{% set one = cr.dsizes ~ '.H' %}
{% set dk = cr.dotds ~ '.L' %}
{% set q = cr.dotds ~ '.H' %}
{% set qe = cr.workq ~ '.L' %}
{% set qb = cr.workq ~ '.H' %}
{% macro lut(base, offset='CR0') %}
    SET LR11 {{ offset }} ;; DEC LR11 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ base }} LR11 ; INC LR11 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ;;
    DEC LR5 1 ; DEC LR2 1 ;;
head:
    SET LR7 CR0 ; ADD LR4 LR1 CR1 ;;
row:
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; SET LR8 LR2 ; SET LR9 CR0 ;;
    LD.MULT R0 LR8 {{ cr.in1 }} ; INC LR8 1 ;;
{% if s0_n > 1 %}
dot:
    MULT.RC.VV LR3 R0 0 LR0 {{ dk }} {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ dk }} ; LD.MULT R0 LR8 {{ cr.in1 }} ; INC LR8 1 ; INC LR9 1 ; BLT.S LR9 LR14 dot ;;
{% endif %}
    MULT.RC.VV LR3 R0 0 LR0 {{ dk }} {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ dk }} ; INC LR9 1 ; LD.MULT R0 LR4 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qb }} ; ACC.ADD ; INC LR4 1 ; LD.MULT R0 LR4 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qb }} ; ACC.ADD ; SET LR11 CR0 ;;
    INC LR11 2 ;;
{% macro split() %}
    MULT.EE LR0 CR0 0 LR0 {{ one }} {{ q }} ; AGG.SUM.FIRST LR0 {{ one }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.work }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.work }} LR10 ; SET LR10 CR1 ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX.FIRST LR0 {{ tail }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.work }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.work }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.work }} LR10 ; INC LR10 127 ; SET LR11 CR1 ;;
    MULT.RC.VE LR10 {{ cr.neg }} 0 LR0 {{ tail }} {{ q }} ; AGG.MAX.FIRST LR0 {{ tail }} ; INC LR10 1 ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX LR0 {{ tail }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.work }} LR0 ;;
{% endmacro %}
{# Lane zero carries statistics; lanes 1..n keep the unrounded scores.
   Center by the quantized maximum and clip only below the rounding-error bound. #}
refine:
    MULT.EE LR0 CR0 0 LR0 {{ one }} {{ q }} ; AGG.SUM.FIRST LR0 {{ one }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.work }} LR0 ; SET LR10 CR1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX.FIRST LR0 {{ tail }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.work }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VE LR10 {{ cr.neg }} 0 LR0 {{ tail }} {{ q }} ; AGG.MAX.FIRST LR0 {{ tail }} ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ tail }} {{ q }} ; AGG.MAX LR0 {{ tail }} ; LD.MULT R0 LR1 CR0 ;;
    MULT.EE LR0 CR1 0 LR0 {{ one }} {{ qb }} ; AGG.MAX LR0 {{ one }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.work }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.EE LR0 {{ cr.floor_gain }} 0 LR0 {{ ds }} {{ q }} ; ACC.MAX ; DEC LR11 1 ; BNE LR11 CR1 refine ;;
    {{ split() }}
    MULT.RC.VE LR0 {{ cr.loghi }} 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; DEC LR10 1 ;;
    MULT.EE LR10 {{ cr.loghi }} 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VE LR10 {{ cr.loghi }} 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.EE LR0 {{ cr.loghi }} 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ;;
    {{ lut(cr.lut_exp2) }}
    MULT.EE LR0 CR0 0 LR0 {{ one }} {{ q }} ; AGG.SUM.FIRST LR0 {{ one }} ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ qe }} {{ cr.work }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ; SET LR10 CR1 ;;
    {{ lut(cr.lut_reciprocal) }}
    MULT.RC.VE LR10 CR1 0 LR0 {{ tail }} {{ qe }} ; AGG.SUM.FIRST LR0 {{ tail }} ; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ qe }} {{ cr.work }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.RC.VE LR10 LR0 0 LR0 {{ tail }} {{ qe }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ cr.workds }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC.MODP2 LR3 LR13 7 ; BEQ LR3 CR0 next_row ;;
    INC LR6 1 ;;
next_row:
    INC LR7 1 ; INC LR4 1 ; BLT.S LR7 LR12 row ;;
    SET LR2 LR8 ; DEC LR15 1 ; BEQ LR15 CR1 end ;;
    B head ;;
end:
    HALT ;;
