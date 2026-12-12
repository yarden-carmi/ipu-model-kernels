{% set chunks = (in0_d3 + 127) // 128 %}
{% macro product(ds, step='', prefetch=true) %}
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 {{ step }} {% if prefetch %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %} ;;
{% endmacro %}
{% set finish = '; INC LR1 1 ; INC LR6 1 ; BLT.S LR6 ' ~ cr.channels ~ ' next_channel' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR6 CR0 ; SET LR8 CR0 ; DEC LR3 1 ;;
    DEC LR8 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
scale_row:
    LD.MULT R0 LR8 {{ cr.in1 }} ; INC LR8 1 ; SET LR7 CR0 ;;
channel:
{% if chunks == 1 and in0_d2 <= 32 %}
    {% for y in range(in0_d2) %}
    {{ product(cr.tail, finish if loop.last else '', not loop.last) }}
    {% endfor %}
{% elif chunks == 1 %}
    SET LR9 CR0 ;;
spatial:
    {{ product(cr.tail, '; INC LR9 1 ; BLT.S LR9 ' ~ cr.rows ~ ' spatial') }}
    {{ product(cr.tail, finish, false) }}
{% else %}
    SET LR9 CR0 ;;
spatial:
    SET LR10 CR0 ;;
full_chunk:
    {{ product(cr.full, '; INC LR10 1 ; BLT.S LR10 ' ~ cr.chunks ~ ' full_chunk') }}
    {{ product(cr.tail, '; INC LR1 1 ; INC LR9 1 ; BLT.S LR9 ' ~ cr.rows ~ ' reload_spatial', false) }}
    INC LR6 1 ; BLT.S LR6 {{ cr.channels }} next_channel ;;
{% endif %}
    HALT ;;
next_channel:
    INC LR7 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR7 {{ cr.lane_limit }} channel ;;
    B scale_row ;;
{% if chunks > 1 %}
reload_spatial:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; B spatial ;;
{% endif %}
