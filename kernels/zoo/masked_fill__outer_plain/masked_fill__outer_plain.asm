{% set d = cr.shape_ds ~ '.L' %}
{% set q = cr.qf_coeff ~ '.L' %}
{% set iq = cr.qf_in2 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set one = cr.reduction_ds ~ '.H' %}
{% set tail = cr.reduction_ds ~ '.L' %}
{% macro save(off, fmt=q, act='identity', ds=d) -%}
    ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ fmt }} {{ cr.work }} {{ off }}
{%- endmacro %}
{% macro vec(off, base, scalar, acc, fmt=q, extra='') %}
    LD.MULT R0 {{ off }} {{ base }} ;;
    MULT.VE LR0 {{ scalar }} 0 LR0 {{ d }} {{ fmt }} ; {{ acc }} {{ extra }} ;;
{% endmacro %}
{% macro reduce(tag, acc) %}
    SET LR3 CR0 ; SUB LR6 LR10 CR1 ;;
    LD.MULT R0 LR3 {{ cr.work }} ; BEQ LR3 LR6 {{ tag }}_last ;;
{{ tag }}_loop:
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; {{ acc }} LR0 {{ d }} ; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.work }} ;;
    BLT.S LR3 LR6 {{ tag }}_loop ;;
{{ tag }}_last:
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; {{ acc }} LR0 {{ tail }} ;;
{% endmacro %}
{% macro collect(tag, start) %}
    SET LR8 CR0 ; SET LR7 {{ start }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ;;
    LD.MULT R0 LR7 {{ cr.work }} ;;
    SUB LR9 LR4 CR1 ; BEQ LR8 LR9 {{ tag }}_collect_last ;;
{{ tag }}_collect:
    MULT.EE LR0 CR1 0 LR0 {{ d }} {{ q }} ; AGG.MAX.FIRST LR8 {{ one }} ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.work }} ;;
    INC LR8 1 ;;
    BLT.S LR8 LR9 {{ tag }}_collect ;;
{{ tag }}_collect_last:
    MULT.EE LR0 CR1 0 LR0 {{ d }} {{ q }} ; AGG.MAX.FIRST LR8 {{ one }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR14 CR0 ;;
    INC LR14 128 ;;
    ADD LR15 LR14 LR14 ; ADD LR6 LR12 LR10 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.coeff }} LR9 ;;
    INC LR9 1 ;;
{% endfor %}
    LD.MULT.CYCLIC LR6 {{ cr.coeff }} LR15 ;;
tile:
    SET LR6 CR0 ;;
    INC.MODP2 LR6 LR11 7 ;;
    SET LR4 LR10 ; BEQ LR6 CR0 append_bias ;;
    DEC LR4 1 ;;
append_bias:
    LD.MULT R0 LR4 {{ cr.in2 }} ;;
    MULT.EE LR6 CR1 0 LR0 {{ d }} {{ iq }} ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR5') }} ;;
    ADD LR7 LR5 CR1 ; SET LR8 CR0 ;;
column:
    SET LR3 CR0 ; SET LR4 LR10 ; ADD LR6 LR1 CR1 ;;
    BLT.S LR6 LR12 prepare ;;
    BEQ LR8 LR13 prepare_bin ;;
prepare:
    LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR15 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VS LR0 0 LR0 {{ d }} {{ cr.qf_in1 }}.L ; ACC.SUB {{ save('LR4',q,'relu') }} ;;
    {{ vec('LR2',cr.in0,'CR1','ACC.ADD.FIRST',cr.qf_in0 ~ '.L','; INC LR2 1') }}
    B bias ;;
prepare_bin:
    MULT.RC.VE LR15 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST {{ save('LR4') }} ; ADD LR6 LR12 LR3 ;;
    {{ vec('LR6',cr.coeff,'CR1','ACC.ADD.FIRST') }}
bias:
    {{ vec('LR3',cr.in2,'CR1','ACC.ADD',iq,save('LR3')) }}
    LD.MULT R0 LR5 {{ cr.work }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.work }} LR0 ;;
    {# Masked lanes borrow the always-eligible appended row for max. #}
    MULT.EE LR8 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.work }} LR14 ;;
    MULT.RC.VE LR14 LR8 0 LR0 {{ d }} {{ q }} ; ACC.SUB ; LD.MULT R0 LR4 {{ cr.work }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR3') }} ;;
    INC LR3 1 ; INC LR4 1 ;;
    BGE.S LR3 LR10 max_start ;;
    ADD LR6 LR1 CR1 ;;
    BLT.S LR6 LR12 prepare ;;
    BEQ LR8 LR13 prepare_bin ;;
    B prepare ;;
max_start:
    LD.MULT R0 LR5 {{ cr.work }} ;;
    MULT.EE LR8 CR1 0 LR0 {{ d }} {{ q }} ; AGG.MAX.FIRST LR0 {{ one }} ;;
    {{ reduce('max','AGG.MAX') }}
    ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.work }} LR7 ;;
    LD.MULT R1 LR7 {{ cr.work }} ; SET LR3 CR0 ; SET LR4 LR10 ;;
exp_loop:
    MULT.EE LR14 {{ cr.log2e }} 0 LR0 {{ d }} {{ q }} ; ACC.SUB.FIRST ; LD.MULT R0 LR3 {{ cr.work }} ;;
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR3',q,'exp2') }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.work }} LR0 ;;
    LD.MULT R0 LR4 {{ cr.work }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST {{ save('LR3') }} ;;
    INC LR3 1 ; INC LR4 1 ;;
    BLT.S LR3 LR10 exp_loop ;;
    MULT.EE LR14 {{ cr.log2e }} 0 LR0 {{ d }} {{ q }} ; ACC.SUB.FIRST ; LD.MULT R0 LR5 {{ cr.work }} ; ADD LR9 LR7 LR14 ;;
    MULT.EE LR8 {{ cr.log2e }} 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR9',q,'exp2',one) }} ;;
    LD.MULT R0 LR9 {{ cr.work }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ d }} {{ q }} ; AGG.SUM.FIRST LR0 {{ one }} ;;
    {{ reduce('sum','AGG.SUM') }}
    ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.work }} LR9 ; INC LR7 1 ; INC LR8 1 ; ADD LR6 LR1 CR1 ;;
    BLT.S LR6 LR12 full_columns ;;
    BGE.S LR13 LR8 column ;;
    B log_start ;;
full_columns:
    BLT.S LR8 LR14 column ;;
log_start:
    SET LR4 LR8 ; ADD LR6 LR5 CR1 ;;
    {{ collect('max','LR6') }}
    ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR5 ; ADD LR6 LR6 LR14 ;;
    {{ collect('sum','LR6') }}
    INC LR5 1 ;;
    ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR5 ; ADD LR9 LR12 LR10 ; SET LR3 CR0 ;;
    INC LR9 1 ; SET LR6 CR0 ;;
    INC LR6 24 ;;
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR0 ;;
spline:
    MULT.RC.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR9 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR5',q,'relu') }} ; INC LR9 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR14 ;;
    MULT.RC.VE LR14 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB.FIRST ; LD.MULT R0 LR9 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.MAX {{ save('LR5') }} ; INC LR9 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR14 ;;
    LD.MULT R0 LR9 {{ cr.coeff }} ;;
    MULT.RC.VV LR14 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST {{ save('LR3') }} ; INC LR9 1 ;;
    INC LR3 1 ;;
    BLT.S LR3 LR6 spline ;;
    DEC LR5 1 ;;
    LD.MULT R0 LR5 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ; SET LR3 CR0 ; LD.MULT R0 LR3 {{ cr.work }} ; DEC LR6 1 ;;
log_sum:
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB ; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.work }} ;;
    BLT.S LR3 LR6 log_sum ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB ;;
    ADD LR6 LR1 CR1 ;;
    BGE.S LR6 LR12 tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ d }} {{ oq }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B tile ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.shape_ds }}.H {{ oq }} {{ cr.out0 }} LR1 ;;
    HALT ;;
