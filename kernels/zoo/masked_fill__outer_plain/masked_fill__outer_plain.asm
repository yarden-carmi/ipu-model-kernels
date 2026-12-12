{% set d = cr.shape_ds ~ '.L' %}
{% set q = cr.coeff_ds ~ '.L' %}
{% set iq = cr.qf_in2 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% macro save(off, act='identity') -%}
    ; ACTIVATE.QUANTIZE {{ act }} {{ d }} {{ q }} {{ cr.work }} {{ off }}
{%- endmacro %}
{% macro vec(off, base, scalar, acc, fmt=q, extra='') %}
    LD.MULT R0 {{ off }} {{ base }} ;;
    MULT.VE LR0 {{ scalar }} 0 LR0 {{ d }} {{ fmt }} ; {{ acc }} {{ extra }} ;;
{% endmacro %}
{% macro bias_load() %}
{% if s1_broadcast == 'row' %}
    LD.MULT R0 LR4 {{ cr.in2 }} ;;
    MULT.EE LR5 CR1 0 LR0 {{ d }} {{ iq }} ; ACC.ADD ;;
{% else %}
    {{ vec('LR1',cr.in2,'CR1','ACC.ADD',iq) }}
{% endif %}
{% endmacro %}
{% macro append_row() %}
    ADD LR7 LR4 LR10 ;; LD.MULT R0 LR7 {{ cr.coeff }} ;;
    MULT.EE LR5 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD ;;
{% endmacro %}
{# Retain the rounding residual of a kept logit for the exponent pass. #}
{% macro residual() %}
    ADD LR7 LR2 LR9 ;; INC LR7 67 ;; LD.MULT R0 LR2 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB {{ save('LR7') }} ;;
{% endmacro %}
{% macro reduce(tag, op, base='LR0', end='LR13') %}
    SET LR2 {{ base }} ; SUB LR7 {{ end }} CR1 ; LD.MULT R0 {{ base }} {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.work }} ;;
    BEQ LR2 LR7 {{ tag }}_last ;;
{{ tag }}:
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.{{ op }} ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.work }} ;;
    BLT.S LR2 LR7 {{ tag }} ;;
{{ tag }}_last:
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.{{ op }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ; SET LR7 CR0 ;;
    INC LR14 128 ; INC LR15 128 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR7 ;; INC LR7 1 ;;
{% endfor %}
tile:
    SET LR2 CR0 ; SET LR3 LR1 ; SET LR4 CR0 ;;
    SET LR5 CR0 ;;
    ADD LR6 LR9 CR1 ;;
    BEQ LR1 LR10 prepare ;;
    INC LR4 {{ in0_d2 // 128 }} ; INC LR5 {{ in0_d2 % 128 }} ;;
    {{ vec('LR1',cr.coeff,'CR1','ACC.ADD.FIRST') }}
    ADD LR7 LR1 CR1 ;; BNE LR7 LR12 bin_bias ;;
    ADD LR7 LR4 LR10 ;; LD.MULT R0 LR7 {{ cr.coeff }} ;;
    MULT.EE LR5 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST {{ save('LR6') }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.work }} LR14 ;;
    {{ vec('LR1',cr.coeff,'CR1','ACC.ADD.FIRST') }}
    SET LR7 LR8 ;; INC LR7 193 ;; LD.MULT R0 LR7 {{ cr.coeff }} ;;
    MULT.RC.VV LR14 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD ;;
bin_bias:
    {{ bias_load() }}
    ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR6 ; SET LR4 CR0 ; SET LR5 CR0 ;;
prepare:
    BEQ LR1 LR10 appended ;;
    BEQ LR2 LR11 bin_column ;;
    {{ vec('LR3',cr.in0,'CR1','ACC.ADD.FIRST',cr.qf_in0 ~ '.L') }}
    ADD LR7 LR1 CR1 ;; BNE LR7 LR12 ordinary_bias ;;
    ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR2 ;;
    ADD LR7 LR4 LR10 ;; LD.MULT R0 LR7 {{ cr.coeff }} ;;
    MULT.EE LR5 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST {{ save('LR9') }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.work }} LR14 ;;
    {{ vec('LR2',cr.work,'CR1','ACC.ADD.FIRST') }}
    SET LR7 LR8 ;; INC LR7 193 ;; LD.MULT R0 LR7 {{ cr.coeff }} ;;
    MULT.RC.VV LR14 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD ;;
ordinary_bias:
    {{ bias_load() }}
    ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR2 ;;
    {{ residual() }}
    {{ vec('LR8',cr.coeff,'CR1','ACC.ADD.FIRST') }}
    LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR0 ;;
    ADD LR7 LR2 LR13 ;;
    MULT.RC.VS LR0 0 LR0 {{ d }} {{ cr.qf_in1 }}.L ; ACC.SUB {{ save('LR7','relu') }} ;;
    LD.MULT R0 LR7 {{ cr.work }} ;; LD.MULT.CYCLIC LR6 {{ cr.work }} LR14 ;;
    MULT.RC.VE LR14 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR14 R0 0 LR0 {{ d }} {{ q }} ; ACC.SUB ; LD.MULT.CYCLIC LR2 {{ cr.work }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR2') }} ;;
    B next_column ;;
appended:
    {{ vec('LR8',cr.coeff,'CR0','ACC.ADD.FIRST') }}
    {{ append_row() }}
    {{ bias_load() }}
    ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR2 ;;
    {{ residual() }}
    B keep_all ;;
bin_column:
    {{ vec('LR6',cr.work,'CR1','ACC.ADD.FIRST',q,save('LR2')) }}
    {{ residual() }}
keep_all:
    ADD LR7 LR2 LR13 ;;
    {{ vec('LR8',cr.coeff,'CR1','ACC.ADD.FIRST',q,save('LR7')) }}
next_column:
    INC LR2 1 ; INC LR5 1 ; ADD LR3 LR3 LR10 ;;
    BNE LR5 LR15 column_check ;;
    SET LR5 CR0 ; INC LR4 1 ;;
column_check:
    BLT.S LR2 LR13 prepare ;;
    {{ reduce('max_loop','MAX') }}
    ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR9 ; SET LR2 CR0 ;;
    LD.MULT.CYCLIC LR9 {{ cr.work }} LR14 ;;
    ADD LR3 LR9 LR13 ;; INC LR3 68 ;; ADD LR4 LR3 LR13 ;; SET LR5 LR3 ;;
refine:
    MULT.RC.VE LR14 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB.FIRST ; LD.MULT R0 LR2 {{ cr.work }} ;;
    ADD LR7 LR2 LR9 ;; INC LR7 67 ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR7 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR5','relu') }} ;;
    INC LR2 1 ; INC LR5 1 ;; BLT.S LR2 LR13 refine ;;
    {{ reduce('refine_max','MAX','LR3','LR4') }}
    DEC LR3 1 ;; ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR3 ; SET LR2 CR0 ;;
exp_loop:
    MULT.RC.VE LR14 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.work }} ;;
    ADD LR7 LR2 LR9 ;; INC LR7 67 ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB ; LD.MULT R0 LR7 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB ; LD.MULT R0 LR3 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR6','relu') }} ;;
    {{ vec('LR6',cr.work,cr.log2e,'ACC.SUB.FIRST',q,save('LR6','exp2')) }}
    ADD LR7 LR2 LR13 ; LD.MULT.CYCLIC LR6 {{ cr.work }} LR0 ;;
    LD.MULT R0 LR7 {{ cr.work }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST {{ save('LR2') }} ;;
    INC LR2 1 ;; BLT.S LR2 LR13 exp_loop ;;
    {{ reduce('sum_loop','ADD') }}
    ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.work }} LR0 ; SET LR4 LR8 ; ADD LR5 LR6 CR1 ; SET LR3 CR0 ;;
    INC LR4 1 ; INC LR3 64 ; SET LR2 CR0 ;;
spline:
    MULT.RC.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR6','relu') }} ;;
    INC LR4 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.work }} LR14 ;;
    MULT.RC.VE LR14 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB.FIRST ; LD.MULT R0 LR4 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.MAX {{ save('LR6') }} ;;
    INC LR4 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.work }} LR14 ;; LD.MULT R0 LR4 {{ cr.coeff }} ;;
    MULT.RC.VV LR14 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST {{ save('LR5') }} ; INC LR4 1 ;;
    INC LR5 1 ; INC LR2 1 ;;
    BLT.S LR2 LR3 spline ;;
    {{ vec('LR9',cr.work,'CR1','ACC.ADD.FIRST') }}
    ADD LR7 LR9 LR13 ;; INC LR7 67 ;;
    {{ vec('LR7',cr.work,'CR1','ACC.ADD') }}
    SET LR2 CR0 ; ADD LR5 LR6 CR1 ; DEC LR3 1 ;;
    LD.MULT R0 LR5 {{ cr.work }} ;;
log_sum:
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB ; INC LR5 1 ; INC LR2 1 ; LD.MULT R0 LR5 {{ cr.work }} ;;
    BLT.S LR2 LR3 log_sum ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB ;;
    ADD LR7 LR1 CR1 ;; BEQ LR7 LR12 tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ d }} {{ oq }} {{ cr.out0 }} LR1 ;; INC LR1 1 ; B tile ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.shape_ds }}.H {{ oq }} {{ cr.out0 }} LR1 ;;
    HALT ;;
