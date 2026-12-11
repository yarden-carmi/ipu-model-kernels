{% set d = cr.shape_ds ~ '.L' %}
{% set q = cr.coeff_ds ~ '.L' %}
{% set single = cr.coeff_ds ~ '.H' %}
{% set iq = cr.qf_in2 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% macro save(off, fmt=q, act='identity') -%}
    ; ACTIVATE.QUANTIZE {{ act }} {{ d }} {{ fmt }} {{ cr.work }} {{ off }}
{%- endmacro %}
{% macro vec(off, base, scalar, acc, fmt=q, extra='') %}
    LD.MULT R0 {{ off }} {{ base }} ;;
    MULT.VE LR0 {{ scalar }} 0 LR0 {{ d }} {{ fmt }} ; {{ acc }} {{ extra }} ;;
{% endmacro %}
{% macro bias_load(row, lane, acc, vector=false) %}
    LD.MULT R0 {{ row }} {{ cr.in2 }} ;;
{% if vector %}
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ iq }} ; {{ acc }} ;;
{% else %}
    MULT.EE {{ lane }} CR1 0 LR0 {{ d }} {{ iq }} ; {{ acc }} ;;
{% endif %}
{% endmacro %}
{% macro shifted_exp(row, dst) %}
    LD.MULT R0 LR6 {{ cr.work }} ;;
    MULT.EE LR0 {{ cr.log2e }} 0 LR0 {{ d }} {{ q }} ; ACC.SUB.FIRST ; LD.MULT R0 {{ row }} {{ cr.work }} ;;
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save(dst,q,'exp2') }} ;;
{% endmacro %}
{% macro reduce(tag, op) %}
    SET LR3 CR0 ; SUB LR8 LR10 CR1 ; LD.MULT R0 LR0 {{ cr.work }} ;;
    BEQ LR3 LR8 {{ tag }}_last ;;
{{ tag }}:
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; AGG.{{ op }} LR0 {{ d }} ; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.work }} ;;
    BLT.S LR3 LR8 {{ tag }} ;;
{{ tag }}_last:
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; AGG.{{ op }} LR0 {{ d }} ;;
{% endmacro %}
{% macro pack(tag, offset) %}
    ADD LR6 LR5 {{ offset }} ;;
    INC LR6 4 ; SET LR7 CR0 ;;
{{ tag }}:
    LD.MULT R0 LR6 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; AGG.SUM.FIRST LR7 {{ single }} ;;
    INC LR6 1 ; INC LR7 1 ;;
    BLT.S LR7 LR15 {{ tag }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR14 CR0 ; SET LR9 CR0 ;;
    INC LR14 128 ; ADD LR5 LR10 LR10 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR9 ;;
    INC LR9 1 ;;
{% endfor %}
tile:
    SET LR15 LR14 ; ADD LR8 LR1 CR1 ; SET LR7 CR0 ;;
    BNE LR8 LR12 column ;;
    SUB LR15 LR11 LR2 ;;
    INC LR15 1 ;;
column:
    # The appended row is eligible even if every ordinary row is masked.
    LD.MULT R0 LR1 {{ cr.coeff }} ;;
    MULT.EE LR7 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ;;
{% if s1_broadcast == 'col' %}
    SET LR9 CR0 ;;
{% if (s2_reduction - 1) % 128 %}
    INC LR9 {{ (s2_reduction - 1) % 128 }} ;;
{% endif %}
    {{ bias_load('LR13','LR9','ACC.ADD') }}
{% else %}
    {{ bias_load('LR1','LR7','ACC.ADD') }}
{% endif %}
    ADD LR8 LR5 CR1 ;;
    ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR8 ; SET LR3 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.work }} LR14 ;;
prepare:
    # As in the seed, replace masked logits with the appended logit for max,
    # and multiply their exponentials by zero before summing.
    ADD LR9 LR12 LR10 ; ADD LR6 LR3 LR10 ; ADD LR8 LR3 CR1 ;;
    BNE LR8 LR10 keep_load ;;
    INC LR9 73 ;;
keep_load:
    {{ vec('LR9',cr.coeff,'CR1','ACC.ADD.FIRST') }}
    BGE.S LR2 LR11 bin_keep ;;
    LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ d }} {{ cr.qf_in1 }}.L ; ACC.SUB ;;
bin_keep:
    ACTIVATE.QUANTIZE relu {{ d }} {{ q }} {{ cr.work }} LR6 ;;
    BGE.S LR2 LR11 bin_value ;;
    {{ vec('LR4',cr.in0,'CR1','ACC.ADD.FIRST',cr.qf_in0 ~ '.L') }}
    B bias ;;
bin_value:
    ADD LR9 LR12 LR3 ;;
    {{ vec('LR9',cr.coeff,'CR1','ACC.ADD.FIRST') }}
bias:
{% if s1_broadcast == 'col' %}
    {{ bias_load('LR3','LR0','ACC.ADD',true) }}
{% else %}
    {{ bias_load('LR1','LR7','ACC.ADD') }}
{% endif %}
    ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR5 ; LD.MULT R0 LR6 {{ cr.work }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR14 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR14 R0 0 LR0 {{ d }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR3') }} ;;
    INC LR3 1 ;;
    BLT.S LR3 LR10 prepare_next ;;
    B max_start ;;
prepare_next:
    INC LR4 1 ; B prepare ;;
max_start:
    # Flatten the block reduction: exp(LSE(block) - M) is the sum of
    # exp(x - M) in that block. The global max M lets us combine the
    # original rows directly, with no rounded block intermediates.
    MULT.RC.VE LR14 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ;;
    {{ reduce('max_loop','MAX') }}
    ADD LR6 LR5 LR7 ;;
    INC LR6 4 ;;
    ACTIVATE.QUANTIZE identity {{ single }} {{ q }} {{ cr.work }} LR6 ; SET LR3 CR0 ;;
exp_loop:
    {{ shifted_exp('LR3','LR5') }}
    ADD LR9 LR3 LR10 ; LD.MULT.CYCLIC LR5 {{ cr.work }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.work }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST {{ save('LR3') }} ;;
    INC LR3 1 ;;
    BLT.S LR3 LR10 exp_loop ;;
    ADD LR8 LR5 CR1 ;;
    {{ shifted_exp('LR8','LR5') }}
    {{ vec('LR5',cr.work,'CR1','ACC.ADD.FIRST') }}
    {{ reduce('sum_loop','SUM') }}
    ADD LR6 LR6 LR14 ;;
    ACTIVATE.QUANTIZE identity {{ single }} {{ q }} {{ cr.work }} LR6 ; INC LR7 1 ; INC LR2 1 ; INC LR4 1 ;;
    BLT.S LR7 LR15 column ;;

    {{ pack('pack_sum','LR14') }}
    ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR5 ;;
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR0 ; ADD LR9 LR12 LR10 ; SET LR3 CR0 ;;
    SET LR6 CR0 ;;
    INC LR9 1 ; INC LR6 24 ;;
spline:
    MULT.RC.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR9 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR5',q,'relu') }} ; INC LR9 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR14 ;;
    MULT.RC.VE LR14 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB.FIRST ; LD.MULT R0 LR9 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.MAX {{ save('LR5') }} ; INC LR9 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR14 ;;
    LD.MULT R0 LR9 {{ cr.coeff }} ;;
    # Preserve scalar maxima while using a disjoint bank for the spline.
    ADD LR8 LR5 LR3 ;;
    ADD LR8 LR8 LR14 ;;
    INC LR8 4 ;;
    MULT.RC.VV LR14 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST {{ save('LR8') }} ; INC LR9 1 ; INC LR3 1 ;;
    BLT.S LR3 LR6 spline ;;
    {{ pack('pack_max','CR0') }}
    SET LR3 CR0 ; ADD LR8 LR5 LR14 ; SET LR6 CR0 ;;
    INC LR8 4 ; INC LR6 24 ;;
log_sum:
    LD.MULT R0 LR8 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB ; INC LR3 1 ; INC LR8 1 ;;
    BLT.S LR3 LR6 log_sum ;;
    ADD LR8 LR1 CR1 ;;
    BGE.S LR8 LR12 tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ d }} {{ oq }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B tile ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.shape_ds }}.H {{ oq }} {{ cr.out0 }} LR1 ;;
    HALT ;;
