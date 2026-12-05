{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.masks ~ '.L' %}

{% macro tap(last) %}
    MULT.RC.VE LR15 LR13 0 LR15 {{ full }} {{ qi }} ; ACC.ADD ; INC LR13 1 ; INC LR7 1 {% if not last %}; LD.MULT.CYCLIC LR7 {{ cr.weights }} LR15{% endif %} ;;
{% endmacro %}

{# Advance a packed spatial coordinate (128 pixels per memory row). #}
{% macro advance(row, lane, pixels, tag) %}
{% if pixels // 128 %}
    INC {{ row }} {{ pixels // 128 }} ;;
{% endif %}
{% if pixels % 128 %}
    INC {{ lane }} {{ pixels % 128 }} ;;
    BLT.S {{ lane }} LR14 {{ tag }} ;;
    DEC {{ lane }} 128 ; INC {{ row }} 1 ;;
{{ tag }}:
{% endif %}
{% endmacro %}

class_token:
    LD.MULT R0 LR5 {{ cr.embedding }} ;;
    MULT.VE LR15 CR1 0 LR15 {{ full }} {{ cr.qf_embedding }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.blocks }} class_token ;;

patch_y:
    SET LR1 LR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
patch_x:
    SET LR7 CR0 ; SET LR6 CR0 ;;
block:
{% if bias %}
    LD.MULT R0 LR6 {{ cr.bias_rows }} ;;
{% endif %}
    MULT.VE LR15 {{ 'CR1' if bias else 'CR0' }} 0 LR15 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; SET LR8 LR1 ; SET LR12 CR0 ;;
channel:
    SET LR9 LR8 ; SET LR10 LR2 ; SET LR11 CR0 ;;
kernel_y:
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR13 LR10 ;;
    LD.MULT.CYCLIC LR7 {{ cr.weights }} LR15 ; DEC LR13 1 ;;
{% for x in range(kw) %}{{ tap(loop.last) }}{% endfor %}
    INC LR11 1 ;;
    {{ advance('LR9', 'LR10', in0_d3, 'next_ky') }}
    BLT.S LR11 {{ cr.kernel_bounds }}.L kernel_y ;;
    ADD LR8 LR8 {{ cr.plane }} ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.kernel_bounds }}.H channel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.blocks }} block ;;
    {{ advance('LR1', 'LR2', stride, 'next_x') }}
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.patch_w }} patch_x ;;
    INC LR0 {{ stride * in0_d3 // 128 }} ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.patch_h }} patch_y ;;
    HALT ;;
