{% set full = cr.ds_pair ~ '.H' %}
{% set tail = cr.ds_pair ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro prod(c, a) %}
    MULT.VE LR14 {{ c }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ a }} ;;
{% endmacro %}
{% macro row(ds, prefetch=false, control='') %}
    MULT.RC.VE LR14 LR0 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3
    ; INC LR3 1 {% if prefetch %}; LD.MULT.CYCLIC LR3 {{ cr.next_in }} LR14 {% endif %}
    {{ control }} ;;
{% endmacro %}

    SET LR14 CR0 ; SET LR0 CR0 ; SET LR3 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ;; LD.LUT 1 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ;; LD.LUT 2 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ;; LD.LUT 3 {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ;; LD.LUT 4 {{ cr.lut_exp2 }} LR14 ;;
    SET LR14 CR0 ;;
    {{ prod('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.out0 }} LR14 ;;
    BEQ LR12 CR0 scalar_ready ;;
    BEQ {{ cr.qf_in0 }}.L LR8 scalar_ready ;;
    LD.MULT R0 LR14 {{ cr.out0 }} ;;
    {{ prod(cr.fp_top, 'ADD.FIRST') }}
    {{ prod(cr.fp_base, 'SUB') }}
    {{ prod(cr.nx_scale, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.out0 }} LR14 ;;
scalar_ready:
    LD.MULT R0 LR14 {{ cr.out0 }} ;;
    DEC LR3 1 ; LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR14 ; SET LR6 CR0 ;;
    {% for n in range(1, 9) %}
    INC LR6 1 ;;
    BEQ LR9 LR6 setup_{{ n }} ;;
    {% endfor %}

    {# Arbitrary chunk counts use a pipelined runtime loop. #}
group:
    SET LR5 CR1 ;;
    INC LR5 1 ;;
chunk:
    {{ row(full, true, '; INC LR5 1 ; BLT.S LR5 LR9 chunk') }}
    BEQ LR3 LR10 finish ;;
    {{ row(tail, true, '; B group') }}
finish:
    {{ row(tail, false, '; HALT') }}

    {% for n in range(1, 9) %}
setup_{{ n }}:
    BEQ LR11 CR1 final_{{ n }} ;;
stream_{{ n }}:
    {% for i in range(n - 1) %}
    {{ row(full, true) }}
    {% endfor %}
    {{ row(tail, true, '; BLT.S LR3 LR7 stream_' ~ n) }}
final_{{ n }}:
    {% for i in range(n - 1) %}
    {{ row(full, true) }}
    {% endfor %}
    {{ row(tail, false, '; HALT') }}
    {% endfor %}
