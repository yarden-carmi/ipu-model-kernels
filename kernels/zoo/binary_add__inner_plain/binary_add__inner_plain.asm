{% set ds = cr.ds_width ~ '.L' %}
{% set one = cr.ds_width ~ '.H' %}
{% set q = cr.scratch_qf ~ '.L' %}
{% set signed = cr.scratch_qf ~ '.H' %}
{% macro lut(table) %}
    SET LR9 CR0 ;;
    DEC LR9 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR9 ; INC LR9 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ;;
    SET LR1 CR0 ;;
    INC LR1 128 ;;
    SET LR2 CR0 ;;
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
    SET LR5 CR0 ;;
plane:
{{ lut(cr.lut_exp2) }}
    SET LR3 CR0 ;;
exponent:
    # The rounded sum estimates the row max only. Recompute the sum for exp2
    # so logit quantization does not erase differences between nearby values.
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR3 {{ cr.bias }} ;;
    MULT.VE LR1 CR1 0 LR0 {{ ds }} {{ cr.qf_bias }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }} {{ signed }} {{ cr.logits }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.logits }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ signed }} ; AGG.MAX.FIRST LR0 {{ ds }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ signed }} {{ cr.logits }} LR0 ; LD.MULT R1 LR15 {{ cr.bias }} ;;
    MULT.EE LR1 CR1 0 LR0 {{ ds }} {{ cr.qf_bias }}.L ; ACC.SUB.FIRST ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R1 LR3 {{ cr.bias }} ; INC LR2 1 ;;
    MULT.VE LR1 {{ cr.log2e }} 0 LR0 {{ ds }} {{ cr.qf_bias }}.L ; ACC.ADD ; LD.MULT R0 LR0 {{ cr.logits }} ; ADD LR6 LR3 CR0 ; INC LR3 1 ;;
    MULT.EE LR0 {{ cr.log2e }} 0 LR0 {{ ds }} {{ signed }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ q }} {{ cr.exps }} LR6 ; BLT.S LR3 LR15 exponent ;;
{{ lut(cr.lut_reciprocal) }}
    SET LR3 CR0 ;;
normalize:
    LD.MULT.CYCLIC LR3 {{ cr.exps }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.SUM.FIRST LR0 {{ ds }} ; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ q }} {{ cr.logits }} LR0 ; INC LR3 1 ;;
    LD.MULT R1 LR0 {{ cr.logits }} ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; BLT.S LR3 LR15 normalize ;;
    INC LR5 1 ;;
    BLT.S LR5 LR14 plane ;;
    HALT ;;
