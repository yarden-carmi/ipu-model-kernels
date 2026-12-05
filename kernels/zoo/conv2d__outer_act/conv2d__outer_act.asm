{% set dw = groups == in0_d1 and groups == out0_d1 %}
{% set ni = 1 if dw else in0_d1 %}
{% set nweights = 8 * (1 + 9 * ni) %}
{% set pack = [out0_d3, [1, 128 // out0_d2]|max]|min %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}
{% macro digits(src, first) %}
    LD.MULT.CYCLIC LR9 {{ cr.weights }} LR0 ;;
    {% for digit in range(8) %}
    MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first and digit == 0 else '' }} LR6 {{ cr.full }}.H ; INC LR9 1{% if not loop.last %} ; LD.MULT.CYCLIC LR9 {{ cr.weights }} LR0{% endif %} ;;
    {% endfor %}
{% endmacro %}
{% macro tap(dy, dx) %}
    SET LR14 LR11 ; SET LR15 LR12 ;;
    {% if dy %}INC LR14 {{ dy }} ;;{% endif %}
    {% if dx %}INC LR15 {{ dx }} ;;{% endif %}
    BLT.S LR14 CR0 skip_{{dy}}_{{dx}} ;;
    BGE.S LR14 {{ cr.hlim }} skip_{{dy}}_{{dx}} ;;
    BLT.S LR15 CR0 skip_{{dy}}_{{dx}} ;;
    BGE.S LR15 {{ cr.wlim }} skip_{{dy}}_{{dx}} ;;
    SET LR10 LR5 ;;
    {{ offset('LR10', dy * in0_d3 + dx) }}
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    {{ digits('LR2', false) }}
    B end_{{dy}}_{{dx}} ;;
skip_{{dy}}_{{dx}}:
    INC LR9 8 ;;
end_{{dy}}_{{dx}}:
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    SET LR13 CR0 ;;
channel:
    SET LR3 CR0 ; SET LR12 CR0 ;;
    DEC LR12 1 ;;
tile:
    SET LR6 CR0 ; SET LR7 CR0 ;;
column:
    SET LR4 CR0 ; SET LR11 CR0 ; SET LR5 LR12 ;;
    DEC LR11 1 ;;
    {{ offset('LR5', -in0_d3) }}
pixel:
    SET LR9 LR8 ;;
    {{ digits('CR1', true) }}
    {% if dw %}
    SET LR2 LR13 ;;
    {% else %}
    SET LR2 CR0 ;;
input_channel:
    {% endif %}
    {% for dy in range(3) %}{% for dx in range(3) %}{{ tap(dy,dx) }}{% endfor %}{% endfor %}
    {% if not dw %}
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.cilim }} input_channel ;;
    {% endif %}
    INC LR6 1 ; INC LR4 1 ;;
    {{ offset('LR11', stride) }}
    {{ offset('LR5', stride * in0_d3) }}
    BLT.S LR4 {{ cr.oh }} pixel ;;
    INC LR3 1 ; INC LR7 1 ;;
    {{ offset('LR12', stride) }}
    BGE.S LR3 {{ cr.ow }} last_tile ;;
    SET LR14 CR0 ;;
    {{ offset('LR14', pack) }}
    BLT.S LR7 LR14 column ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.packed }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.packed }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR13 1 ;;
    {{ offset('LR8', nweights) }}
    BLT.S LR13 {{ cr.co }} channel ;;
    HALT ;;
