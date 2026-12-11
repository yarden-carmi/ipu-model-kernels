{% set d = cr.shape_ds ~ '.L' %}
{% set q = cr.qf_coeff ~ '.L' %}
{% set wq = cr.chunks ~ '.H' %}
{% set iq = cr.qf_in2 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% macro vec(off, base, scalar, acc, fmt=q, extra='') %}
    LD.MULT R0 {{ off }} {{ base }} ;;
    MULT.VE LR0 {{ scalar }} 0 LR0 {{ d }} {{ fmt }} ; {{ acc }} {{ extra }} ;;
{% endmacro %}
{% macro save(off, fmt=q, act='identity') -%}
    ; ACTIVATE.QUANTIZE {{ act }} {{ d }} {{ fmt }} {{ cr.work }} {{ off }}
{%- endmacro %}
{% macro tmp(n) %}
    SET LR15 LR13 ;;
    INC LR15 96 ;;
    INC LR15 {{ n }} ;;
{% endmacro %}
{% macro reduce(tag, acc) %}
    SET LR2 CR0 ;;
{{ tag }}_loop:
    {{ vec('LR2',cr.work,'CR1',acc,q if tag == 'max' else wq,'; INC LR2 1') }}
    BGE.S LR13 LR2 {{ tag }}_loop ;;
{% endmacro %}
{% macro keep(tag, fmt=q) %}
    LD.MULT R0 LR11 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ;;
    BGE.S LR1 {{ cr.chunks }}.L {{ tag }}_ones ;;
    LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ d }} {{ cr.qf_in1 }}.L ; ACC.SUB {{ save('LR15',fmt,'relu') }} ; B {{ tag }}_ready ;;
{{ tag }}_ones:
    ACTIVATE.QUANTIZE identity {{ d }} {{ fmt }} {{ cr.work }} LR15 ;;
{{ tag }}_ready:
    LD.MULT.CYCLIC LR15 {{ cr.work }} LR0 ;;
{% endmacro %}
{% macro start_columns() %}
    SET LR2 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR3 LR1 ;;
{% endmacro %}
{% macro next_column(label) %}
    ADD LR3 LR3 LR10 ; INC LR2 1 ; INC.MODP2 LR5 CR1 7 ;;
    BNE LR5 CR0 {{ label }} ;;
    INC LR4 1 ; B {{ label }} ;;
{% endmacro %}
{% macro last_lane() %}
    SUB LR7 LR12 CR1 ;;
    BNE LR1 LR7 no_append ;;
    LD.MULT R1 LR15 {{ cr.work }} ;;
    ADD LR7 LR4 CR1 ;;
    LD.MULT R0 LR7 {{ cr.coeff }} ;;
    MULT.EE LR5 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST {{ save('LR15') }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.coeff }} LR14 ;;
    LD.MULT R0 LR15 {{ cr.work }} ;;
    MULT.RC.VV LR14 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST {{ save('LR15') }} ;;
    MULT.VE LR14 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD ;;
no_append:
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR14 CR0 ;;
    INC LR14 128 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.coeff }} LR9 ;;
    INC LR9 1 ;;
{% endfor %}
tile:
    # Keep the lane orientation of the seed: each lane now owns one output.
    SET LR2 LR13 ; SUB LR4 LR8 CR1 ; SET LR5 CR0 ;;
    INC.MODP2 LR5 LR13 7 ;;
    {{ tmp(1) }}
    BGE.S LR1 {{ cr.chunks }}.L padded ;;
    ADD LR7 LR8 LR1 ;;
    INC LR7 1 ;;
    {{ vec('LR7',cr.coeff,'CR1','ACC.ADD.FIRST',q,save('LR15')) }}
    B append ;;
padded:
    MULT.EE LR0 CR0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST {{ save('LR15') }} ;;
append:
    {{ last_lane() }}
    LD.MULT R0 LR4 {{ cr.in2 }} ;;
    MULT.EE LR5 CR1 0 LR0 {{ d }} {{ iq }} ; ACC.ADD {{ save('LR15') }} ;;
    # Save the unmasked bin separately. Masked entries borrow it for max
    # and are given zero weight in the exponential sum.
    {{ tmp(3) }}
    ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR15 ;;
    {{ start_columns() }}
    # The bin must be computed first so the other columns can borrow it.
select_start:
    {{ tmp(1) }}
    BGE.S LR1 {{ cr.chunks }}.L select_padded ;;
    {{ vec('LR3',cr.in0,'CR1','ACC.ADD.FIRST',cr.qf_in0 ~ '.L',save('LR15')) }}
    B select_append ;;
select_padded:
    MULT.EE LR0 CR0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST {{ save('LR15') }} ;;
select_append:
    {{ last_lane() | replace('no_append','select_no_append') }}
    LD.MULT R0 LR4 {{ cr.in2 }} ;;
    MULT.EE LR5 CR1 0 LR0 {{ d }} {{ iq }} ; ACC.ADD {{ save('LR15') }} ;;
    {{ tmp(2) }}
    {{ keep('select') }}
    {{ tmp(3) }}
    {{ vec('LR15',cr.work,'CR1','ACC.ADD.FIRST') }}
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; ACC.SUB ;;
    {{ tmp(1) }}
    LD.MULT R0 LR15 {{ cr.work }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR2') }} ;;
    ADD LR7 LR2 CR1 ;;
    BEQ LR7 LR13 select_end ;;
    {{ next_column('select_start') }}
select_end:
    {{ tmp(3) }}
    {{ vec('LR15',cr.work,'CR1','ACC.ADD.FIRST',q,save('LR13')) }}
    {{ reduce('max','ACC.MAX') }}
    {{ tmp(4) }}
    ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR15 ;;
    LD.MULT.CYCLIC LR15 {{ cr.work }} LR14 ;;
    {{ start_columns() }}
exp_loop:
    {{ tmp(1) }}
    SUB LR7 LR12 CR1 ;;
    BEQ LR1 LR7 exp_stored ;;
    BEQ LR2 LR13 exp_stored ;;
    {{ vec('LR3',cr.in0,'CR1','ACC.ADD.FIRST',cr.qf_in0 ~ '.L') }}
    LD.MULT R0 LR4 {{ cr.in2 }} ;;
    MULT.EE LR5 CR1 0 LR0 {{ d }} {{ iq }} ; ACC.ADD ; B exp_diff ;;
exp_stored:
    {{ vec('LR2',cr.work,'CR1','ACC.ADD.FIRST') }}
exp_diff:
    MULT.RC.VE LR14 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB ;;
    SET LR7 LR11 ;;
    INC LR7 192 ;;
    INC LR7 98 ;;
    {{ vec('LR7',cr.coeff,'CR1','ACC.SUB',q,'; DEC LR7 1') }}
    {{ vec('LR7',cr.coeff,'CR1','ACC.MAX',q,save('LR15')) }}
    {{ vec('LR15',cr.work,'CR1','ACC.SUB.FIRST',q,save('LR15',q,'relu')) }}
    {{ vec('LR15',cr.work,cr.log2e,'ACC.SUB.FIRST',q,save('LR2',wq,'exp2')) }}
    BEQ LR2 LR13 sum_start ;;
    {{ tmp(2) }}
    {{ keep('exp',wq) }}
    LD.MULT R0 LR2 {{ cr.work }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ wq }} ; ACC.ADD.FIRST {{ save('LR2',wq) }} ;;
    {{ next_column('exp_loop') }}
sum_start:
    MULT.EE LR0 CR0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ;;
    {{ reduce('sum','ACC.ADD') }}
    {{ tmp(5) }}
    ACTIVATE.QUANTIZE identity {{ d }} {{ wq }} {{ cr.work }} LR15 ;;
    LD.MULT.CYCLIC LR15 {{ cr.work }} LR0 ;;
    SET LR5 LR15 ; SET LR9 LR11 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; INC LR9 1 ;;
    INC LR6 96 ;;
spline:
    MULT.RC.VE LR0 CR1 0 LR0 {{ d }} {{ wq }} ; ACC.ADD.FIRST ; LD.MULT R0 LR9 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD {{ save('LR5',q,'relu') }} ; INC LR9 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR14 ;;
    MULT.RC.VE LR14 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB.FIRST ; LD.MULT R0 LR9 {{ cr.coeff }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.MAX {{ save('LR5') }} ; INC LR9 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.work }} LR14 ;;
    LD.MULT R0 LR9 {{ cr.coeff }} ;;
    MULT.RC.VV LR14 R0 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST {{ save('LR2') }} ; INC LR9 1 ;;
    INC LR2 1 ;;
    BLT.S LR2 LR6 spline ;;
    {{ tmp(4) }}
    {{ vec('LR15',cr.work,'CR1','ACC.ADD.FIRST') }}
    SET LR7 CR0 ;;
log_sum:
    LD.MULT R0 LR7 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB ; INC LR7 1 ;;
    LD.MULT R0 LR7 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB ; INC LR7 1 ;;
    BLT.S LR7 LR6 log_sum ;;
    SET LR7 LR11 ;;
    INC LR7 192 ;;
    INC LR7 99 ;;
    {{ vec('LR7',cr.coeff,'CR1','ACC.ADD') }}
    ADD LR6 LR1 CR1 ;;
    BGE.S LR6 LR12 tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ d }} {{ oq }} {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B tile ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.shape_ds }}.H {{ oq }} {{ cr.out0 }} LR1 ;;
    HALT ;;
