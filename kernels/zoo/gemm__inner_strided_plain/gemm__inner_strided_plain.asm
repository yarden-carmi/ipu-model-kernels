{# Extend the original K-lane AGG dot path: one accumulator lane per
   logical M row, and one sequence of output rows per N channel. #}
{% set aligned = k % in0_d3 == 0 %}
{% set tail = (out0_d1 - 1) % 128 %}
{% set full = cr.full ~ '.L' %}
{% set active = cr.dot ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro weight(slot) -%}
LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1
{%- endmacro %}
{% macro bias() %}
{% for p in range(4) %}
    {{ weight('LR0') }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; {% if aligned %}ACC.ADD{% else %}AGG.SUM{% endif %}{% if loop.first %}.FIRST{% endif %}{% if not aligned %} LR3 {{ active }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.stage }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.stage }} LR0 ; SET LR7 CR0 ;;
    INC LR7 1 ; LD.MULT R0 LR7 {{ cr.stage }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endmacro %}
{% macro dot(steps=false) %}
{% for p in range(4) %}
    MULT.RC.VV LR{{ ([0, 1, 2, 14][p]) if aligned else 0 }} R0 0 LR0 {{ active }} {{ qi }} ; AGG.SUM LR3 {{ active }}{% if loop.last and steps %} ; {{ steps }}{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR9 CR0 ;;
    SET LR15 {{ cr.out0_d0 }} ; SET LR10 CR0 ; SET LR13 CR0 ;;
    DEC LR5 1 ;;
{% if aligned %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    INC LR1 128 ; INC LR2 128 ;;
    INC LR2 128 ;;
{% endif %}
batch:
    SET LR8 {{ cr.n }} ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
channel:
    {{ weight('LR0') }} ; SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR7 1 ; MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_out0 }}.L {{ cr.stage }} LR7 ;;
{% for i in range((out0_d1 + 127) // 128 // 255) %}
    INC LR6 255 ;;
{% endfor %}
    INC LR6 {{ ((out0_d1 + 127) // 128) % 255 }} ;;
{% if aligned %}
    SET LR12 LR9 ; SET LR13 LR4 ;;
tile:
    SET LR14 CR0 ; SET LR11 LR12 ; SET LR4 LR13 ;;
    INC LR14 1 ;;
    BEQ LR6 LR14 tail_count ;;
    INC LR14 126 ; B seed ;;
tail_count:
    SET LR14 CR0 ;;
    INC LR14 {{ tail }} ;;
seed:
    {{ bias() }}
    SET LR10 {{ cr.pitch }} ; SET LR12 LR14 ; SET LR14 LR2 ;;
    INC LR14 128 ;;
chunk:
    SET LR7 LR11 ; SET LR3 CR0 ; {{ weight('LR0') }} ;;
    {{ weight('LR1') }} ;;
    {{ weight('LR2') }} ;;
    {{ weight('LR14') }} ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ; BEQ LR3 LR12 last_lane ;;
lane:
    {{ dot('ADD LR7 LR7 ' ~ cr.pitch ~ ' ; LD.MULT R0 LR7 ' ~ cr.in0) }}
    INC LR3 1 ;;
    BNE LR3 LR12 lane ;;
last_lane:
    {{ dot('ADD LR7 LR7 ' ~ cr.pitch ~ ' ; INC LR11 1 ; DEC LR10 1') }}
    BNE LR10 CR0 chunk ;;
    SET LR12 LR7 ;;
    SUB LR12 LR12 {{ cr.pitch }} ;;
    INC LR12 1 ;;
{% else %}
    SET LR2 LR9 ; SET LR11 LR10 ; SET LR12 LR13 ;;
    SET LR1 LR4 ;;
tile:
    SET LR3 CR0 ; SET LR14 CR0 ;;
    INC LR14 1 ;;
    BEQ LR6 LR14 tail_count ;;
    INC LR14 126 ; B lane ;;
tail_count:
    SET LR14 CR0 ;;
    INC LR14 {{ tail }} ;;
lane:
    ADD LR4 LR1 LR12 ; SET LR7 CR0 ;;
    {{ bias() }}
    INC LR11 {{ k % in0_d3 }} ; ADD LR12 LR12 {{ cr.advance }} ;;
    INC LR7 {{ in0_d3 }} ;;
    BLT.S LR11 LR7 no_wrap ;;
    SUB LR11 LR11 LR7 ; SUB LR12 LR12 {{ cr.channel }} ;;
    ADD LR7 LR2 {{ cr.pitch }} ;;
    INC LR7 1 ; B phase_ready ;;
no_wrap:
    ADD LR7 LR2 {{ cr.pitch }} ;;
phase_ready:
    BEQ LR11 CR0 chunk ;;
    INC LR7 1 ;;
chunk:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% for p in range(4) %}
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ active }} {{ qi }} ; AGG.SUM LR3 {{ active }}{% if loop.last %} ; INC LR2 1{% endif %} ;;
{% endfor %}
    BNE LR2 LR7 chunk ;;
    BEQ LR11 CR0 cursor_ready ;;
    DEC LR2 1 ;;
cursor_ready:
    BEQ LR3 LR14 lanes_done ;;
    INC LR3 1 ; B lane ;;
lanes_done:
    ADD LR4 LR1 {{ cr.channel }} ;;
{% endif %}
    DEC LR6 1 ;;
    BEQ LR6 CR0 last_tile ;;
    {{ store(cr.full) }}
    B tile ;;
last_tile:
    {{ store(cr.tail) }}
    DEC LR8 1 ;;
    BNE LR8 CR0 channel ;;
{% if aligned %}
    SET LR9 LR12 ;;
{% else %}
    SET LR9 LR2 ; SET LR10 LR11 ; SET LR13 LR12 ;;
{% endif %}
    DEC LR15 1 ;;
    BNE LR15 CR0 batch ;;
    HALT ;;
