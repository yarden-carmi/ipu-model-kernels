{% macro dot_chunk() %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
{% for i in range(4) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.full }}.L{% if i < 3 %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro pixels(tag, count, tail, skip) %}
    SET LR12 CR0 ; SET LR1 CR0 ;;
pixel_{{ tag }}:
    ADD LR9 LR10 LR10 ;;
    DEC LR9 1 ;;
    LD.MULT.CYCLIC LR9 {{ cr.w }} LR0 ; INC LR9 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR1 CR15.L ; LD.MULT.CYCLIC LR9 {{ cr.w }} LR0 ; INC LR9 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 CR15.L ; SET LR2 LR3 ; SET LR4 LR14 ;;
{% for chunk in range((k + 127) // 128) %}
    {{ dot_chunk() }}
{% endfor %}
    ADD LR3 LR3 {{ cr.chunks }} ; INC LR1 1 ; INC LR12 1 ;;
    BLT.S LR1 LR6 no_store_{{ tag }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR1 CR0 ;;
no_store_{{ tag }}:
    BLT.S LR12 {{ count }} pixel_{{ tag }} ;;
{% if tail %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endif %}
{% if skip %}
{% if (32 * out0_d3 + 127) // 128 > (((out0_d2 % 32) * out0_d3 + 127) // 128) %}
    SET LR9 CR0 ; MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
zero_{{ tag }}:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR9 1 ;;
    BLT.S LR9 LR15 zero_{{ tag }} ;;
{% endif %}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR10 CR0 ;;
    SET LR14 {{ cr.bias_rows }} ; DEC LR5 1 ;;
    DEC LR14 1 ;;
channel:
    SET LR11 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
batch:
{% if out0_d2 // 32 %}
    SET LR13 CR0 ;;
group:
    {{ pixels('full', cr.group_pixels, 'CR12.L' if (32 * out0_d3) % 128 else none, false) }}
    INC LR13 1 ;;
    BLT.S LR13 {{ cr.groups }} group ;;
{% endif %}
{% if out0_d2 % 32 %}
    {{ pixels('last', cr.last_pixels, 'CR12.H' if ((out0_d2 % 32) * out0_d3) % 128 else none, true) }}
{% endif %}
    INC LR11 1 ;;
    BLT.S LR11 LR7 batch ;;
    ADD LR14 LR14 {{ cr.weight_step }} ; INC LR10 1 ;;
    BLT.S LR10 LR8 channel ;;
    HALT ;;
