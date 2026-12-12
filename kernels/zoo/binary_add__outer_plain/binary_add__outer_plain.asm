{% set q = cr.qf_in0 ~ '.L' %}
{% set bq = cr.qf_bias ~ '.L' %}
{% set eq = cr.scalar ~ '.H' %}
{% set ds = cr.width ~ '.L' %}
{% macro lut(base) %}
    SUB LR13 LR0 CR1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ base }} LR13 ; INC LR13 1 ;;
{% endfor %}
{% endmacro %}
{% macro stripe(ds, id) %}
    SET LR2 LR1 ; SET LR7 LR9 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.MAX.FIRST ;;
    DEC LR7 1 ; BEQ LR7 CR0 max_end_{{ id }} ;;
max_{{ id }}:
    ADD LR2 LR2 LR10 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.MAX ; DEC LR7 1 ;;
    BNE LR7 CR0 max_{{ id }} ;;
max_end_{{ id }}:
    ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.added }} LR0 ;;
{{ lut(cr.lut_exp2) }}
    LD.MULT R1 LR0 {{ cr.added }} ; SET LR2 LR1 ; SUB LR8 LR0 CR1 ;;
    SUB LR7 LR9 CR1 ;;
exp_{{ id }}:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.bias }} ;;
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ ds }} {{ bq }} ; ACC.ADD ; LD.MULT R0 LR15 {{ cr.bias }} ;;
    MULT.VE LR12 {{ cr.log2e }} 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ ds }} {{ bq }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ eq }} {{ cr.exps }} LR8 ; INC LR8 1 ; ADD LR2 LR2 LR10 ;;
    BLT.S LR8 LR7 exp_{{ id }} ;;
{{ lut(cr.lut_reciprocal) }}
    LD.MULT.CYCLIC LR0 {{ cr.exps }} LR0 ; SET LR8 CR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ ds }} {{ eq }} ; ACC.ADD.FIRST ; SUB LR7 LR9 CR1 ;;
    BEQ LR7 CR0 sum_end_{{ id }} ;;
sum_{{ id }}:
    INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.exps }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ ds }} {{ eq }} ; ACC.ADD ; BLT.S LR8 LR7 sum_{{ id }} ;;
sum_end_{{ id }}:
    ACTIVATE.QUANTIZE reciprocal {{ ds }} {{ eq }} {{ cr.added }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.added }} ; SET LR2 LR1 ; SET LR8 CR0 ;;
out_{{ id }}:
    LD.MULT.CYCLIC LR8 {{ cr.exps }} LR0 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ ds }} {{ eq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ eq }} {{ cr.added }} LR11 ;;
    LD.MULT R0 LR11 {{ cr.added }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ eq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR8 1 ;;
    ADD LR2 LR2 LR10 ; BLT.S LR8 LR9 out_{{ id }} ;;
{% endmacro %}
    INC LR12 128 ; SET LR11 CR1 ; SET LR4 CR0 ;;
    SUB LR5 LR10 CR1 ;;
channel:
    SET LR1 LR4 ; SET LR6 CR0 ; BEQ LR5 CR0 tail ;; 
full:
{{ stripe(ds, 'full') }}
    INC LR1 1 ; INC LR6 1 ;;
    BLT.S LR6 LR5 full ;;
tail:
{{ stripe(cr.width ~ '.H', 'tail') }}
    SUB LR4 LR2 LR5 ;;
    BLT.S LR4 LR15 channel ;;
    HALT ;;
