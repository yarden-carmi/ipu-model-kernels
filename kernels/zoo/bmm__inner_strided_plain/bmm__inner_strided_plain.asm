{% set n = cr.dsizes ~ '.L' %}
{% set one = cr.dsizes ~ '.H' %}
{% set logq = cr.scratch_qf ~ '.L' %}
{% set expq = cr.scratch_qf ~ '.H' %}
{% set bq = cr.qf_bias ~ '.L' %}
{% macro lut(table) %}
    SET LR12 CR0 ;;
    DEC LR12 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR12 ; INC LR12 1 ;;
{% endfor %}
{% endmacro %}
{# Keep logits in ACC. Export only the two statistics through spare lanes. #}
{% macro stats() %}
    ACTIVATE.QUANTIZE identity {{ n }} {{ logq }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ n }} {{ logq }} ; AGG.MAX.FIRST LR1 {{ n }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ n }} {{ logq }} ; AGG.MAX.FIRST LR10 {{ n }} ;;
    MULT.VE LR0 {{ cr.minus_one }} 0 LR0 {{ n }} {{ logq }} ; AGG.MAX LR10 {{ n }} ; ACTIVATE.QUANTIZE identity {{ cr.extra_ds }}.L {{ logq }} {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
    MULT.EE LR8 CR1 0 LR0 {{ n }} {{ logq }} ; ACC.SUB ; LD.MULT.CYCLIC LR5 {{ cr.bias }} LR0 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR6 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR13 CR0 ;;
    INC LR13 128 ;;
    SET LR5 CR1 ; DEC LR4 1 ;;
    ADD LR8 LR13 LR1 ; ADD LR10 LR1 CR1 ;;
head:
    SET LR7 CR0 ;;
query:
    SET LR11 LR2 ; SET LR9 LR3 ; SET LR12 LR3 ;;
    INC LR12 61 ; DEC LR11 1 ; DEC LR9 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR0 ; INC LR11 1 ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ n }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR0 ; INC LR11 1 ; INC LR9 1 ;;
feature:
    MULT.RC.VE LR0 LR9 0 LR0 {{ n }} {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR0 ; INC LR11 1 ; INC LR9 1 ; BLT.S LR9 LR12 feature ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ n }} {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR9 1 ;;
    SET LR11 LR7 ; SET LR9 CR0 ;;
    LD.MULT R0 LR11 {{ cr.bias }} ; INC LR11 3 ; INC LR9 13 ;;
    MULT.VE LR0 CR1 0 LR0 {{ n }} {{ bq }} ; ACC.ADD ; ADD LR11 LR8 CR1 ;;
center:
    {# Shift by a lower bound on the maximum before clipping the tail. The
       next pass sees a smaller dynamic range without clipping the winner. #}
    {{ stats() }}
    MULT.RC.VE LR0 LR11 0 LR0 {{ n }} {{ logq }} ; ACC.ADD ; LD.MULT R0 LR0 {{ cr.bias }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ n }} {{ bq }} ; ACC.MAX ; DEC LR9 1 ; BGT.S LR9 CR1 center ;;
    {{ stats() }}
    {# The upper bound makes exp2's argument nonpositive. Retain a residual
       row so the exponent input does not inherit the coarse logits grid. #}
    MULT.RC.VE LR0 LR11 0 LR0 {{ n }} {{ logq }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ n }} {{ logq }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ n }} {{ logq }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ n }} {{ logq }} {{ cr.tmp }} LR5 ;;
    LD.MULT.CYCLIC LR5 {{ cr.bias }} LR0 ; INC LR5 1 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
    {{ lut(cr.lut_exp2) }}
    LD.MULT R0 LR5 {{ cr.tmp }} ; DEC LR5 1 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ n }} {{ logq }} ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ n }} {{ logq }} ; ACC.ADD ; ACTIVATE.QUANTIZE exp2 {{ n }} {{ expq }} {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    {{ lut(cr.lut_reciprocal) }}
    MULT.RC.VS LR0 0 LR0 {{ n }} {{ expq }} ; AGG.SUM.FIRST LR0 {{ n }} ; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ expq }} {{ cr.tmp }} LR5 ;;
    LD.MULT R1 LR5 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ n }} {{ expq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ n }} {{ expq }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ n }} {{ expq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ n }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR7 1 ;;
    BEQ LR3 CR0 query_upper ;;
    SET LR3 CR0 ; INC LR6 1 ; B query_next ;;
query_upper:
    INC LR3 64 ;;
query_next:
    BLT.S LR7 LR14 query ;;
    INC LR2 64 ; DEC LR15 1 ; BEQ LR15 CR1 end ;;
    B head ;;
end:
    HALT ;;
