{% set kds = cr.width ~ '.L' %}
{% set nds = cr.width ~ '.H' %}
{% set one = cr.scalar ~ '.L' %}
{% set eq = cr.scalar ~ '.H' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set cq = cr.center_qf ~ '.L' %}
{% macro lut(base) %}
    SET LR10 CR0 ; LD.LUT 0 {{ base }} LR10 ;;
{% for i in range(1,5) %}
    INC LR10 1 ; LD.LUT {{ i }} {{ base }} LR10 ;;
{% endfor %}
{% endmacro %}
{% macro dot() %}
    MULT.RC.VV LR2 R0 0 LR0 {{ kds }} {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ kds }}
{%- endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ; DEC LR13 1 ;;
head:
    SET LR6 CR0 ;;
row:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; SET LR7 LR3 ; SET LR9 CR0 ; SUB LR8 LR14 CR1 ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ; DEC LR9 1 ; BEQ LR8 CR0 last_dot ;;
dot_loop:
    {{ dot() }} ; INC LR9 1 ; INC LR7 1 ; DEC LR8 1 ; LD.MULT R0 LR7 {{ cr.in1 }} ; BNE LR8 CR1 dot_loop ;;
last_dot:
    {{ dot() }} ; INC LR9 1 ; LD.MULT R1 LR6 {{ cr.bias }} ;;
    MULT.VE LR15 CR1 0 LR0 {{ nds }} {{ cr.qf_bias }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ nds }} {{ oq }} {{ cr.tmp }} LR0 ;;

    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ nds }} {{ oq }} ; ACC.SUB ; SET LR10 CR1 ; ACTIVATE.QUANTIZE identity {{ nds }} {{ oq }} {{ cr.tmp }} LR10 ;;
    MULT.VE LR0 CR1 0 LR0 {{ nds }} {{ oq }} ; AGG.MAX.FIRST LR0 {{ nds }} ; INC LR10 1 ; ACTIVATE.QUANTIZE identity {{ one }} {{ oq }} {{ cr.tmp }} LR10 ;;
    LD.MULT R1 LR10 {{ cr.tmp }} ;;
    {# Snapshot the coarse max in MULT while fetching the logit residual. #}
    MULT.EE LR15 CR1 0 LR0 {{ nds }} {{ oq }} ; ACC.SUB.FIRST ; DEC LR10 1 ; LD.MULT R1 LR10 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ nds }} {{ oq }} ; ACC.ADD ;;
    MULT.VE LR15 CR1 0 LR0 {{ nds }} {{ oq }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ nds }} {{ cq }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ nds }} {{ cq }} ; AGG.MAX.FIRST LR0 {{ nds }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ cq }} {{ cr.tmp }} LR10 ;;
    {{ lut(cr.lut_exp2) }}
    SET LR10 CR1 ; LD.MULT R1 LR10 {{ cr.tmp }} ;;
    MULT.EE LR15 {{ cr.log2e }} 0 LR0 {{ nds }} {{ cq }} ; ACC.SUB.FIRST ;;
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ nds }} {{ cq }} ; ACC.ADD ; INC LR10 1 ; ACTIVATE.QUANTIZE exp2 {{ nds }} {{ eq }} {{ cr.tmp }} LR10 ;;
    {{ lut(cr.lut_reciprocal) }}
    DEC LR10 2 ; LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ nds }} {{ eq }} ; AGG.SUM.FIRST LR0 {{ nds }} ; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ eq }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ nds }} {{ eq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ nds }} {{ oq }} {{ cr.out0 }} LR4 ;;

    INC LR2 {{ s0_k }} ; INC LR4 1 ;;
    BLT.S LR2 LR15 next_row ;;
    SET LR2 CR0 ; INC LR5 1 ;;
next_row:
    INC LR6 1 ; BLT.S LR6 LR13 row ;;
    DEC LR12 1 ; BEQ LR12 CR1 done ;;
    ADD LR3 LR3 LR14 ; B head ;;
done:
    HALT ;;
