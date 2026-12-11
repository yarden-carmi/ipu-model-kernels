{% set full = cr.full ~ '.L' %}
{% set one = cr.full ~ '.H' %}
{% set tail = cr.tails ~ '.L' %}
{% set otail = cr.tails ~ '.H' %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set u = cr.unsigned ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{% macro mul(src='LR0', coeff='CR1', fmt=u) %}MULT.VE {{ src }} {{ coeff }} 0 LR0 {{ full }} {{ fmt }}{% endmacro %}
{% macro broadcast(index, coeff='CR1', fmt=u) %}MULT.EE {{ index }} {{ coeff }} 0 LR0 {{ full }} {{ fmt }}{% endmacro %}
{% macro store(slot, fmt=u, ds=one, fn='identity') %}ACTIVATE.QUANTIZE {{ fn }} {{ ds }} {{ fmt }} {{ cr.tmp }} {{ slot }}{% endmacro %}
{% macro maximum(ds, first=false) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    {{ mul(fmt=q) }} ; AGG.MAX{% if first %}.FIRST{% endif %} LR0 {{ ds }} ; INC LR2 1 ;;
{% endmacro %}
{% macro exponential(ds) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    {{ mul(coeff=cr.log2e, fmt=q) }} ; ACC.ADD.FIRST ;;
    {{ broadcast('LR10', cr.log2e, q) }} ; ACC.SUB ; LD.MULT R0 LR0 {{ cr.tmp }} ;;
    {{ broadcast('LR0') }} ; ACC.SUB ; {{ store('LR8', u, ds, 'exp2') }} ;;
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    {{ mul(coeff=cr.two) }} ; AGG.SUM.FIRST LR0 {{ ds }} ; {{ store('LR7') }} ; INC LR2 1 ;;
    INC LR7 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR6 LR15 ; SET LR2 CR0 ;;
    INC LR8 2 ; INC LR9 3 ; INC LR10 128 ;;
    INC LR11 160 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR2 ;;
    INC LR2 1 ;;
{% endfor %}
    {{ mul(coeff='CR0') }} ; ACC.ADD.FIRST ; {{ store('LR0', u, one, 'exp2') }} ;;

tile:
    SET LR5 CR0 ;;
    INC LR5 32 ;;
row:
    ADD LR3 LR1 LR12 ; SET LR2 LR1 ;;
    DEC LR3 1 ;;
    BEQ LR2 LR3 max_single ;;
    {{ maximum(full, true) }}
    BEQ LR2 LR3 max_tail ;;
max_loop:
    {{ maximum(full) }}
    BLT.S LR2 LR3 max_loop ;;
max_tail:
    {{ maximum(tail) }}
    BEQ CR0 CR0 max_ready ;;
max_single:
    {{ maximum(tail, true) }}
max_ready:
    {{ store('LR8', q) }} ;;
    LD.MULT R1 LR8 {{ cr.tmp }} ;;
    {# Preserve the maximum separately from the exponential workspace. #}
    {{ broadcast('LR10', fmt=q) }} ; ACC.ADD.FIRST ; {{ store('LR9', q) }} ;;
    SET LR2 LR1 ; SET LR7 LR11 ; BEQ LR2 LR3 exp_tail ;;
exp_loop:
    {{ exponential(full) }}
    BLT.S LR2 LR3 exp_loop ;;
exp_tail:
    {{ exponential(tail) }}
    SET LR1 LR2 ; SET LR2 LR11 ;;
    {{ mul(coeff='CR0') }} ; ACC.ADD.FIRST ;;
sum_loop:
    LD.MULT R0 LR2 {{ cr.tmp }} ;;
    {{ broadcast('LR0') }} ; ACC.ADD ; INC LR2 1 ;;
    BLT.S LR2 LR7 sum_loop ;;
    {{ store('LR8') }} ;;

    {# For each octave use u=clamp(sum/2^k-1, 0, 1) and approximate
       log(1+u) by u*(1-0.453125*u+0.1484375*u*u). #}
    SET LR2 LR11 ; SET LR7 CR1 ; BEQ LR13 CR1 log_done ;;
log_loop:
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    {{ broadcast('LR0', cr.half) }} ; ACC.ADD.FIRST ; {{ store('LR8') }} ; LD.MULT R1 LR0 {{ cr.tmp }} ;;
    {{ broadcast('LR10', cr.two) }} ; ACC.ADD.FIRST ;;
    {{ broadcast('LR0') }} ; ACC.SUB ;;
    {{ mul(coeff='CR0') }} ; ACC.MAX ;;
    {{ store('LR2') }} ;;
    LD.MULT R0 LR2 {{ cr.tmp }} ;;
    {{ broadcast('LR10') }} ; ACC.ADD.FIRST ;;
    {{ broadcast('LR0') }} ; ACC.SUB ;;
    {{ mul(coeff='CR0') }} ; ACC.MAX ; {{ store('LR2') }} ;;
    LD.MULT R0 LR2 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ u }} ; ACC.ADD.FIRST ; {{ store('LR2') }} ;;
    LD.MULT R1 LR2 {{ cr.tmp }} ;;
    {{ broadcast('LR10', cr.cubic) }} ; ACC.ADD.FIRST ; LD.MULT R1 LR0 {{ cr.tmp }} ;;
    {{ broadcast('LR10') }} ; ACC.ADD ;;
    {{ broadcast('LR0', cr.quad) }} ; ACC.SUB ; {{ store('LR2') }} ;;
    LD.MULT R1 LR2 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR10 0 LR0 {{ full }} {{ u }} ; ACC.ADD.FIRST ; {{ store('LR2') }} ; ADD LR7 LR7 LR7 ;;
    INC LR2 1 ;;
    BLT.S LR7 LR13 log_loop ;;
log_done:
    LD.MULT R0 LR9 {{ cr.tmp }} ; SET LR7 LR11 ;;
    {{ broadcast('LR0', fmt=q) }} ; ACC.ADD.FIRST ; BEQ LR7 LR2 result ;;
add_log:
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
    {{ broadcast('LR0') }} ; ACC.ADD ; INC LR7 1 ;;
    BLT.S LR7 LR2 add_log ;;
result:
    {{ store('LR5', qo) }} ; DEC LR6 1 ; DEC LR14 1 ;;
    INC LR5 1 ;;
    BEQ LR6 CR0 pack ;;
    BNE LR5 LR11 row ;;
pack:
    SET LR2 CR0 ; SET LR7 CR0 ;;
    INC LR2 32 ;;
pack_loop:
    LD.MULT R0 LR2 {{ cr.tmp }} ;;
    {{ broadcast('LR0', fmt=qo) }} ; AGG.SUM.FIRST LR7 {{ one }} ; INC LR2 1 ;;
    INC LR7 1 ; BLT.S LR2 LR5 pack_loop ;;
    BEQ LR7 LR10 store_full ;;
    ACTIVATE.QUANTIZE {{ act }} {{ otail }} {{ qo }} {{ cr.out0 }} LR4 ; BEQ CR0 CR0 advance ;;
store_full:
    ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ qo }} {{ cr.out0 }} LR4 ;;
advance:
    INC LR4 1 ; BEQ LR14 CR0 done ;;
    BNE LR6 CR0 tile ;;
    SET LR6 LR15 ; BEQ CR0 CR0 tile ;;
done:
    HALT ;;
