{% set d = cr.shape_ds ~ '.L' %}
{% set q = cr.qf_coeff ~ '.L' %}
{% set iq = cr.qf_in2 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{# Keep the logits and their max on the same grid used for the result. #}
{% set wq = oq %}
{% macro vec(off, base, scalar, acc, fmt=q, extra='') %}
    LD.MULT R0 {{ off }} {{ base }} ;;
    MULT.VE LR0 {{ scalar }} 0 LR0 {{ d }} {{ fmt }} ; {{ acc }} {{ extra }} ;;
{% endmacro %}
{% macro shifted_exp(row) %}
    MULT.RC.VE LR14 {{ cr.log2e }} 0 LR0 {{ d }} {{ wq }} ; ACC.SUB.FIRST ; LD.MULT R0 {{ row }} {{ cr.work }} ;;
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ d }} {{ wq }} ; ACC.ADD {{ save('LR5',q,'exp2') }}{% if row == 'LR3' %} ; INC LR4 1{% endif %} ;;
{% endmacro %}
{% macro save(off, fmt=q, act='identity') -%}
    ; ACTIVATE.QUANTIZE {{ act }} {{ d }} {{ fmt }} {{ cr.work }} {{ off }}
{%- endmacro %}
{% macro bias_load(acc, extra='') %}
{% if s1_broadcast == 'row' %}
    LD.MULT R0 LR6 {{ cr.in2 }} ;;
    MULT.RC.VE LR10 LR7 0 LR0 {{ d }} {{ iq }} ; {{ acc }} {{ extra }} ;;
{% else %}
    LD.MULT R0 LR1 {{ cr.in2 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ iq }} ; {{ acc }} {{ extra }} ;;
{% endif %}
{% endmacro %}
{% macro reduce(tag, acc, square=false, fmt=q) %}
{% set load = 'LD.MULT.CYCLIC LR3 ' ~ cr.work ~ ' LR0' if square else 'LD.MULT R0 LR3 ' ~ cr.work %}
{% set mult = 'MULT.RC.VS LR0 0 LR0' if square else 'MULT.VE LR0 CR1 0 LR0' %}
    SET LR3 CR0 ;;
    {{ load }} ;;
    BEQ LR6 CR0 {{ tag }}_last ;;
{{ tag }}_loop:
    {{ mult }} {{ d }} {{ fmt }} ; {{ acc }} ; INC LR3 1 ; {{ load }} ; BLT.S LR3 LR4 {{ tag }}_loop ;;
{{ tag }}_last:
    {{ mult }} {{ d }} {{ fmt }} ; {{ acc }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR14 CR0 ;;
    ADD LR5 LR11 LR11 ; SUB LR13 LR12 CR1 ;;
    ADD LR2 LR12 LR11 ; SET LR9 CR0 ; SET LR8 CR0 ;;
    INC LR8 128 ; INC LR5 3 ;;
    ADD LR14 LR8 LR8 ;;
    ADD LR10 LR14 LR8 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR9 ;;
    INC LR9 1 ;;
{% endfor %}
{{ vec('LR2',cr.coeff,'CR1','ACC.ADD.FIRST',q,save('LR5',iq)) }}
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR10 ;;
tile:
    # Each lane is one output row. The appended column is always eligible.
    SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR6 {{ r // 128 }} ;;
    INC.MODP2 LR7 LR11 7 ;;
    {{ bias_load('ACC.ADD.FIRST','; LD.MULT R0 LR1 ' ~ cr.coeff) }}
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR11',wq) }} ; SET LR3 CR0 ; SET LR2 LR1 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; ADD LR4 LR11 CR1 ;;
prepare:
{% if in0_d1 % 128 == 0 %}
    BEQ LR1 LR13 border_only ;;
{% endif %}
    MULT.RC.VE LR10 CR1 0 LR0 {{ d }} {{ iq }} ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ cr.qf_in1 }}.L ; ACC.SUB {{ save('LR4',q,'relu') }} ;;
    {{ bias_load('ACC.ADD.FIRST','; LD.MULT R0 LR2 ' ~ cr.in0) }}
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ cr.qf_in0 }}.L ; ACC.ADD ; B prepare_border ;;
{% if in0_d1 % 128 == 0 %}
border_only:
    MULT.RC.VE LR10 CR1 0 LR0 {{ d }} {{ iq }} ; ACC.ADD.FIRST {{ save('LR4') }} ;;
    {{ bias_load('ACC.ADD.FIRST') }}
{% endif %}
prepare_border:
    BNE LR1 LR13 prepared ;;
    ADD LR15 LR12 LR3 ; LD.MULT R0 LR15 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD ;;
prepared:
    # Substitute the eligible bin logit for masked entries for the max pass.
    # The retained gate removes these entries from the exponential sum.
    ACTIVATE.QUANTIZE identity {{ d }} {{ wq }} {{ cr.work }} LR5 ; LD.MULT.CYCLIC LR4 {{ cr.work }} LR8 ;;
    MULT.RC.VE LR8 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST {{ save('LR15',wq) }} ; SUB LR15 LR5 CR1 ;;
    LD.MULT.CYCLIC LR15 {{ cr.work }} LR8 ;;
    LD.MULT R0 LR11 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ wq }} ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR8 R0 0 LR0 {{ d }} {{ wq }} ; ACC.SUB ; LD.MULT R0 LR5 {{ cr.work }} ;;
    MULT.RC.VV LR8 R0 0 LR0 {{ d }} {{ wq }} ; ACC.ADD {{ save('LR3',wq) }} ; INC.MODP2 LR7 CR1 7 ; INC LR2 {{ reduction_chunks }} ;;
    INC LR3 1 ; INC LR4 1 ; BNZ LR7 next_col ;;
    INC LR6 1 ;;
next_col:
    BLT.S LR3 LR11 prepare ;;

    {{ vec('LR11',cr.work,'CR1','ACC.ADD.FIRST',wq) }}
    SUB LR6 LR11 CR1 ;;
    SUB LR4 LR6 CR1 ;;
{{ reduce('max','ACC.MAX',false,wq) }}
{% if 2*r + 2 < segments %}
    SET LR15 CR0 ;;
    INC LR15 {{ segments }} ;;
{% else %}
    SUB LR15 LR5 CR1 ;;
{% endif %}
    ACTIVATE.QUANTIZE identity {{ d }} {{ wq }} {{ cr.work }} LR15 ; SET LR3 CR0 ;;
    LD.MULT.CYCLIC LR15 {{ cr.work }} LR14 ;;
    SET LR4 LR11 ;;
exp_loop:
{{ shifted_exp('LR3') }}
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR0 ;;
    LD.MULT R0 LR4 {{ cr.work }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST {{ save('LR3') }} ;;
    INC LR3 1 ;;
    BLT.S LR3 LR11 exp_loop ;;
{{ shifted_exp('LR11') }}
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ;;
    SUB LR4 LR6 CR1 ;;
{{ reduce('sum','ACC.ADD',true) }}
    ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR5 ; ADD LR9 LR12 LR11 ; SET LR3 CR0 ; SET LR6 CR0 ;;
    INC LR9 1 ; INC LR6 {{ segments }} ;;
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
    LD.MULT R0 LR15 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ wq }} ; ACC.ADD.FIRST ;;
    DEC LR6 1 ;;
    SUB LR4 LR6 CR1 ;;
{{ reduce('log_sum','ACC.SUB') }}
    ADD LR6 LR1 CR1 ;;
    BGE.S LR6 LR12 tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ d }} {{ oq }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B tile ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.shape_ds }}.H {{ oq }} {{ cr.out0 }} LR1 ;;
    HALT ;;
