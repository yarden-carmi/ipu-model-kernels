{% set d = cr.shape_ds ~ '.L' %}
{% set t = cr.shape_ds ~ '.H' %}
{% set one = cr.log2e ~ '.H' %}
{# The internal coefficient rows and in0 both use e1. #}
{% set q = cr.qf_in0 ~ '.L' %}
{% set iq = cr.qf_in2 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% macro save(off, fmt=q, act='identity', ds=d) -%}
    ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ fmt }} {{ cr.work }} {{ off }}
{%- endmacro %}
{% macro bias(acc, tail=false) %}
{% if s1_broadcast == 'col' %}
    LD.MULT R0 LR10 {{ cr.in2 }} ;;
    MULT.EE LR8 CR1 0 LR0 {{ d }} {{ iq }} ; {{ acc }} ;;
{% else %}
    LD.MULT R0 LR3 {{ cr.in2 }} ;;
{% if tail %}
    MULT.EE LR13 CR1 0 LR0 {{ d }} {{ iq }} ; {{ acc }} ;;
{% else %}
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ iq }} ; {{ acc }} ;;
{% endif %}
{% endif %}
{% endmacro %}
{% macro prepare(ds, tail=false) %}
    # Form the unmasked gate and the biased logits. A masked logit is
    # replaced by the eligible bin score for max, then excluded from sum.
{% if not tail or in0_d2 % 128 %}
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.VE LR0 {{ cr.mask_gain }} 0 LR0 {{ d }} {{ cr.qf_in1 }}.L ; ACC.SUB.FIRST ; LD.MULT R1 LR9 {{ cr.coeff }} ;;
    MULT.VE LR0 {{ cr.mask_gain }} 0 LR0 {{ d }} {{ cr.qf_in1 }}.L ; ACC.MAX {{ save('LR4',q,'relu6') }} ;;
    MULT.VE LR14 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB {{ save('LR4',q,'relu') }} ;;
    SET LR6 LR5 ;;
    INC LR6 2 {{ save('LR6',iq,'relu') }} ; LD.MULT R0 LR4 {{ cr.work }} ;;
    MULT.RC.VE LR15 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.work }} LR0 ;;
    MULT.RC.VV LR15 R0 0 LR0 {{ d }} {{ q }} ; ACC.SUB ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.work }} LR0 ; INC LR2 1 ;;
{% if s1_broadcast == 'row' %}
    LD.MULT R0 LR3 {{ cr.in2 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ iq }} ; ACC.ADD {{ save('LR3') }} ;;
{% else %}
    LD.MULT R0 LR10 {{ cr.in2 }} ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ d }} {{ iq }} ; ACC.ADD {{ save('LR3') }} ;;
{% endif %}
{% endif %}
{% endmacro %}
{% macro reduce(tag, operation) %}
    SET LR3 CR0 ; LD.MULT R0 LR0 {{ cr.work }} ;;
    BEQ LR7 CR0 {{ tag }}_tail ;;
{{ tag }}_loop:
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; AGG.{{ operation }} LR0 {{ d }} ; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.work }} ;;
    BLT.S LR3 LR7 {{ tag }}_loop ;;
{{ tag }}_tail:
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; AGG.{{ operation }} LR0 {{ t }} ;;
{% endmacro %}
{% macro shifted_exp(ds, gated) %}
    MULT.EE LR14 {{ cr.log2e }} 0 LR0 {{ d }} {{ q }} ; ACC.SUB.FIRST ; LD.MULT R0 LR3 {{ cr.work }} ;;
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR6',q,'exp2',ds) }}{% if gated %} ; LD.MULT R0 LR4 {{ cr.work }}{% endif %} ;;
    LD.MULT.CYCLIC LR6 {{ cr.work }} LR0 ;;
{% if gated %}
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST {{ save('LR3') }} ; INC LR4 1 ;;
{% else %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST {{ save('LR3') }} ;;
{% endif %}
    INC LR3 1 ;;
{% endmacro %}
{% macro gather(tag, offset) %}
    ADD LR3 LR5 CR0 ; SET LR6 CR0 ;;
    INC LR3 {{ offset }} ; DEC LR6 1 ;;
    MULT.EE LR0 CR0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{ cr.work }} ;;
{{ tag }}:
    MULT.EE LR0 CR1 0 LR0 {{ d }} {{ q }} ; AGG.SUM.FIRST LR6 {{ one }} ; INC LR6 1 ; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.work }} ; BLT.S LR6 LR8 {{ tag }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR10 CR0 ; SET LR14 CR0 ; SET LR13 CR0 ;;
    INC LR14 128 ; SUB LR7 LR12 CR1 ;;
    ADD LR15 LR14 LR14 ;;
{% if in0_d2 % 128 %}
    INC LR13 {{ in0_d2 % 128 }} ;;
{% endif %}
    SET LR9 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR9 ;;
    INC LR9 1 ;;
{% endfor %}
tile:
    SET LR8 CR0 ;;
row:
    # The bin term is eligible independently of the Boolean mask.
    SET LR3 LR7 ; ADD LR9 LR12 LR1 ;;
    BGE.S LR1 LR11 appended ;;
    {{ bias('ACC.ADD.FIRST',true) }}
    LD.MULT R0 LR9 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR5') }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR15 ; SET LR3 CR0 ; SET LR4 LR12 ;;
    ADD LR9 LR12 LR11 ; BEQ LR7 CR0 prepare_tail ;;
prepare_full:
    {{ prepare(d) }}
    INC LR3 1 ; INC LR4 1 ;;
    BLT.S LR3 LR7 prepare_full ;;
prepare_tail:
{% if in0_d2 % 128 %}
    {{ prepare(t,true) }}
    # Overwrite the first padded input lane with the bin, keeping earlier lanes.
    LD.MULT R0 LR3 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR15 CR1 0 LR0 {{ d }} {{ q }} ; AGG.SUM.FIRST LR13 {{ one }} {{ save('LR3') }} ;;
    LD.MULT R0 LR4 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR9 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; AGG.SUM.FIRST LR13 {{ one }} {{ save('LR4') }} ;;
{% else %}
    MULT.RC.VE LR15 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST {{ save('LR3',q,'identity',one) }} ; LD.MULT R0 LR9 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST {{ save('LR4') }} ;;
{% endif %}
    B maximum ;;
appended:
    SET LR3 CR0 ;;
append_chunk:
    {{ bias('ACC.ADD.FIRST') }}
    LD.MULT R0 LR3 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR3') }} ;;
    INC LR3 1 ; BLT.S LR3 LR7 append_chunk ;;
maximum:
    LD.MULT R0 LR7 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; AGG.MAX.FIRST LR0 {{ t }} ;;
    {{ reduce('max','MAX') }}
    SET LR6 LR5 {{ save('LR5',q,'identity',one) }} ;;
    LD.MULT R1 LR5 {{ cr.work }} ;;
    SET LR3 CR0 ; SET LR4 LR12 ; ADD LR6 LR5 CR1 ;;
    BGE.S LR1 LR11 append_exp ;;
    BEQ LR7 CR0 exp_tail ;;
exp_full:
    {{ shifted_exp(d,true) }}
    BLT.S LR3 LR7 exp_full ;;
exp_tail:
    {{ shifted_exp(t,true) }}
    B sum ;;
append_exp:
    BEQ LR7 CR0 append_exp_tail ;;
append_exp_full:
    {{ shifted_exp(d,false) }}
    BLT.S LR3 LR7 append_exp_full ;;
append_exp_tail:
    {{ shifted_exp(t,false) }}
sum:
    MULT.EE LR0 CR0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ;;
    {{ reduce('sum_exp','SUM') }}
    ADD LR4 LR5 CR1 ;;
    SET LR6 CR0 {{ save('LR4',q,'identity',one) }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.work }} LR0 ; ADD LR9 LR12 LR11 ; SET LR3 LR5 ;;
    INC LR9 1 ; ADD LR3 LR3 LR15 ;;
    INC LR3 4 ;;
    SET LR6 LR3 ;;
    INC LR6 25 ;;
spline:
    MULT.RC.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR9 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR4',q,'relu') }} ; INC LR9 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.work }} LR14 ;;
    MULT.RC.VE LR14 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB.FIRST ; LD.MULT R0 LR9 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.MAX {{ save('LR4') }} ; INC LR9 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.work }} LR14 ;;
    LD.MULT R0 LR9 {{ cr.coeff }} ;;
    MULT.RC.VV LR14 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST {{ save('LR3') }} ; INC LR9 1 ;;
    INC LR3 1 ; BLT.S LR3 LR6 spline ;;
    LD.MULT R0 LR5 {{ cr.work }} ; SET LR3 LR5 ;;
    ADD LR3 LR3 LR15 ;;
    INC LR3 4 ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{ cr.work }} ;;
log_sum:
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB ; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.work }} ;;
    BLT.S LR3 LR6 log_sum ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB ; ADD LR6 LR5 LR8 ;;
    INC LR6 4 {{ save('LR6',q,'identity',one) }} ; INC LR8 1 ; INC LR1 1 ;;
    BLT.S LR11 LR1 finish_tile ;;
    SET LR6 CR0 ;;
    INC.MODP2 LR6 LR8 7 ;;
    BNZ LR6 row ;;
finish_tile:
    DEC LR8 2 ;;
    {{ gather('pack_result',4) }}
{% if s2_rows % 128 == 1 %}
    BLT.S LR11 LR1 output_tail ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ d }} {{ oq }} {{ cr.out0 }} LR10 ;;
    INC LR10 1 ;;
    BLT.S LR1 LR11 tile ;;
    BEQ LR1 LR11 tile ;;
    HALT ;;
{% if s2_rows % 128 == 1 %}
output_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ one }} {{ oq }} {{ cr.out0 }} LR10 ;;
    HALT ;;
{% endif %}
