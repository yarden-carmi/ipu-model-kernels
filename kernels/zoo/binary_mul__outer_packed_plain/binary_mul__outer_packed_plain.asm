{# Keep the input stream primed across channel and weight-row boundaries. #}
{% macro row(load=true, control='') %}
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; INC LR14 1 {% if load %}; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 {% endif %}{{ control }} ;;
{% endmacro %}

{% macro prefix(label) %}
{{ row(true, '; INC.MODP2 LR1 LR13 7') }}
{% if width <= 32 %}
{% for i in range(width - 2) %}
{{ row() }}
{% endfor %}
{% else %}
{{ label }}:
{{ row(true, '; INC LR3 1 ; BLT.S LR3 ' ~ cr.width_end ~ ' ' ~ label) }}
{% endif %}
{% endmacro %}

    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;

{% set reset = '; SET LR3 CR0' if width > 32 else '' %}
{% if full_blocks > 0 %}
full_channel:
{{ prefix('full_pixel') }}
{{ row(true, reset ~ '; BLT.S LR1 ' ~ cr.full_block_end ~ ' full_channel') }}
    INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in1 }} ; BLT.S LR5 {{ cr.full_blocks_end }} full_channel ;;
{% endif %}
{% if tail_loop_end >= 0 %}
tail_channel:
{{ prefix('tail_pixel') }}
{{ row(true, reset ~ '; BLT.S LR1 ' ~ cr.tail_loop_end ~ ' tail_channel') }}
{% endif %}
last_channel:
{{ prefix('last_pixel') }}
{{ row(false) }}
    HALT ;;
