{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set chunks = (in0_d1 + 127) // 128 %}
{% macro step(reg, n) %}
{% for off in range(0, n, 255) %}
    INC {{ reg }} {{ [255,n-off]|min }} ;;
{% endfor %}
{% endmacro %}
{% macro dot(load_next) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ qi }} ; AGG.SUM LR7 {{ ds }} ; INC LR5 1 {{ load_next }} ;;
{% endmacro %}
{% macro store(active) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ active }} {{ qo }} {{ cr.out0 }} LR3 ;;
{% endmacro %}
{% macro tap(y, x) %}
{% set tag = y ~ '_' ~ x %}
{% if padding %}
    BLT.S LR11 CR0 skip_{{ tag }} ;;
    BGE.S LR11 {{ cr.input_hw }}.L skip_{{ tag }} ;;
{% endif %}
    LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR0 ; SET LR12 LR14 ;;
{% for chunk in range(chunks) %}
    LD.MULT R0 LR5 {{ cr.weights }} ; INC LR12 1 ;;
    {{ dot('; LD.MULT R0 LR5 ' ~ cr.weights) }}
    {{ dot('; LD.MULT R0 LR5 ' ~ cr.weights) }}
    {{ dot('; LD.MULT.CYCLIC LR12 ' ~ cr.in0 ~ ' LR0' if chunk + 1 < chunks else '') }}
{% endfor %}
{% if x + 1 < kw %}
end_{{ tag }}:
    INC LR11 1 ; INC LR14 {{ chunks }} ;;
{% endif %}
{% endmacro %}
{% macro tap_row(y) %}
{% if padding %}
    BLT.S LR8 CR0 skip_y_{{ y }} ;;
    BGE.S LR8 {{ cr.input_hw }}.H skip_y_{{ y }} ;;
{% endif %}
    SET LR11 LR2 ; SET LR14 LR15 ;;
{% for x in range(kw) %}{{ tap(y, x) }}{% endfor %}
end_y_{{ y }}:
{% if y + 1 < kh %}    INC LR8 1 ; ADD LR15 LR15 {{ cr.row_step }} ;;{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR6 CR0 ;;
channel:
    SET LR1 CR0 ; SET LR9 CR0 ;;
{% if padding %}    DEC LR1 {{ padding }} ; SUB LR9 LR9 {{ cr.row_step }} ;;{% endif %}
oy:
    SET LR2 CR0 ; SET LR7 CR0 ; SET LR10 LR9 ;;
{% if padding %}    DEC LR2 {{ padding }} ; DEC LR10 {{ chunks }} ;;{% endif %}
ox:
    SET LR5 LR6 ; SET LR8 LR1 ; SET LR15 LR10 ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; AGG.SUM.FIRST LR7 {{ ds }} ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; AGG.SUM LR7 {{ ds }} ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; INC LR5 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; AGG.SUM LR7 {{ ds }} ; INC LR5 1 ;;
{% for y in range(kh) %}{{ tap_row(y) }}{% endfor %}
    INC LR2 {{ stride }} ; INC LR7 1 ;;
{% if out0_d3 > 128 %}
    BLT.S LR7 {{ cr.full }}.H next_pixel ;;
    {{ store(ds) }}
    INC LR3 1 ; SET LR7 CR0 ;;
next_pixel:
{% endif %}
    {{ step('LR10', stride * chunks) }}
    BLT.S LR2 {{ cr.ends }}.L ox ;;
    {{ store(cr.tail ~ '.L') }}
    INC LR3 1 ; INC LR1 {{ stride }} ; ADD LR9 LR9 {{ cr.y_step }} ;;
    BLT.S LR1 {{ cr.ends }}.H oy ;;
    SET LR6 LR5 ; BLT.S LR5 {{ cr.weight_end }} channel ;;
    HALT ;;
{% if padding %}
{% for y in range(kh) %}
skip_y_{{ y }}:
    ADD LR5 LR5 {{ cr.skip_y }} ; B end_y_{{ y }} ;;
{% for x in range(kw) %}
skip_{{ y }}_{{ x }}:
    ADD LR5 LR5 {{ cr.weight_tap }} ; B {{ 'end_' ~ y ~ '_' ~ x if x + 1 < kw else 'end_y_' ~ y }} ;;
{% endfor %}
{% endfor %}
{% endif %}
