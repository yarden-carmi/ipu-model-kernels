{# Keep the channel scale and bias resident over all pixel rows. #}
{% macro affine(split, next_load, update, branch) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ update }} ;;
{% if split %}
    MULT.RC.VV LR2 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endif %}
    MULT.RC.VE LR1 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ADD LR11 LR11 {{ cr.blocks }} ; {% if next_load %}{{ next_load }} ; {% endif %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; {{ branch }} ;;
{% endmacro %}
{% macro sweep(tag, split, scale_base) %}
chunk_{{ tag }}:
    LD.MULT.CYCLIC LR6 {{ scale_base }} LR0 ; SET LR12 CR0 ; SET LR10 LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR1 ; SUB LR11 LR6 {{ cr.blocks }} ;;
{% if split %}
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR2 ;;
{% endif %}
    LD.MULT R0 LR10 {{ cr.in0 }} ; BEQ {{ cr.last_pixel }} CR0 tail_{{ tag }} ;;
pixel_{{ tag }}:
    {{ affine(split, 'ADD LR10 LR10 ' ~ cr.blocks ~ ' ; LD.MULT R0 LR10 ' ~ cr.in0, 'INC LR12 1', 'BLT.S LR12 ' ~ cr.last_pixel ~ ' pixel_' ~ tag) }}
tail_{{ tag }}:
    {{ affine(split, '', 'INC LR6 1', 'BLT.S LR6 ' ~ cr.blocks ~ ' chunk_' ~ tag) }}
    HALT ;;
{% endmacro %}

{# Wide, same-format calls retain the split scale to meet the output error bound. #}
    SET LR0 CR0 ; SET LR6 CR0 ; {% if in0_d2 >= 512 %}BEQ {{ cr.qf_in0 }}.L {{ cr.qf_out0 }}.L chunk_precise ; {% endif %} ;;
{{ sweep('fast', false, cr.c0) }}
{% if in0_d2 >= 512 %}
{{ sweep('precise', true, cr.c3) }}
{% endif %}
