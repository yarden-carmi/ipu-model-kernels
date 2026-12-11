{% set q = cr.qf_in0 ~ '.L' %}
{% set ds = cr.ds_pair ~ '.L' %}
{% set one = cr.ds_pair ~ '.H' %}
{% macro lut(base) %}
    SET LR1 CR0 ;;
    {% for i in range(5) %}
    {% if i %}INC LR1 1 ; {% endif %}LD.LUT {{ i }} {{ base }} LR1 ;;
    {% endfor %}
{% endmacro %}
{% macro vec(op, scalar='CR1') %}
    MULT.VE LR0 {{ scalar }} 0 LR0 {{ ds }} {{ q }} ; ACC.{{ op }}
{% endmacro %}
{% macro weight(op) %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ ds }} {{ q }} ; ACC.{{ op }} ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0
{% endmacro %}
{% macro store(fn, width, ptr) %}
    ACTIVATE.QUANTIZE {{ fn }} {{ width }} {{ q }} {{ cr.tmp }} {{ ptr }}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR14 {{ cr.lane_bounds }}.H ; SET LR13 {{ cr.lane_bounds }}.L ;;
    DEC LR14 2 ; DEC LR13 2 ; SET LR4 CR0 ;;
    INC LR4 1 ; SET LR5 CR0 ;;
    INC LR5 2 ;;
row:
    {{ lut(cr.lut) }}
    SET LR6 CR0 ; SET LR1 CR0 ;;
    LD.MULT R0 LR1 {{ cr.constants }} ;;
    {% for i in range(2) %}
    {{ vec('ADD.FIRST' if loop.first else 'ADD') }}{% if loop.first %} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.constants }}{% else %} ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0{% endif %} ;;
    {% endfor %}
    {% macro chunk(label, bound, count) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR8 CR0 ;;
    {% if count > 1 %}
{{ label }}:
    {{ weight('ADD') }} ;;
    {{ weight('ADD') }} ;;
    INC LR8 1{% if count > 2 %} ; BLT.S LR8 {{ bound }} {{ label }}{% endif %} ;;
    {% endif %}
    {{ weight('ADD') }} ;;
    {{ weight('ADD') }} ; INC LR2 1 ;;
    {% endmacro %}
    {% set chunks = (s0_k + 127) // 128 %}
    {% if chunks > 1 %}
    SET LR9 CR0 ;;
    INC LR9 {{ chunks - 1 }} ;;
full_chunk:
    {{ chunk('full_tap', 'LR14', 128) }}
    DEC LR9 1 ;;
    BNE LR9 CR0 full_chunk ;;
    {% endif %}
    {{ chunk('tail_tap', 'LR13', (s0_k - 1) % 128 + 1) }}
    LD.MULT R0 LR5 {{ cr.constants }} ;;
    {{ vec('MAX') }} ; {{ store('generic', ds, 'LR0') }} ;;

    {# Sum GELU, then center with the broadcast mean. #}
    LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR1 LR5 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.SUM.FIRST LR0 {{ ds }} ; {{ store('identity', one, 'LR4') }} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.constants }} LR0 ;;
    LD.MULT R0 LR4 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR0 {{ cr.tmp }} ;;
    {{ vec('ADD') }} ; {{ store('identity', ds, 'LR5') }} ;;

    {# Centered sum of squares; epsilon and gamma account for the channel count. #}
    {{ lut(cr.lut_rsqrt) }}
    LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ ds }} {{ q }} ; AGG.SUM.FIRST LR0 {{ ds }} ; {{ store('identity', one, 'LR4') }} ;;
    LD.MULT R0 LR4 {{ cr.tmp }} ; SET LR1 LR5 ;;
    {{ vec('ADD.FIRST') }} ; INC LR1 2 ; LD.MULT R0 LR1 {{ cr.constants }} ;;
    {{ vec('ADD') }} ; {{ store('rsqrt', one, 'LR4') }} ;;
    LD.MULT R0 LR4 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; {{ store('identity', ds, 'LR5') }} ;;
    LD.MULT R0 LR5 {{ cr.tmp }} ;;
    INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.constants }} LR0 ;;
    {% for i in range(2) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.{{ 'ADD.FIRST' if loop.first else 'ADD' }} ; INC LR1 1 ; {% if loop.first %}LD.MULT.CYCLIC LR1 {{ cr.constants }} LR0{% else %}LD.MULT R0 LR1 {{ cr.constants }}{% endif %} ;;
    {% endfor %}
    {{ vec('ADD') }} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.constants }} ;;
    {{ vec('ADD') }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.s0_m }} row ;;
    HALT ;;
