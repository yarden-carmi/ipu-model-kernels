{# Walk each head's spatial rows, gathering contiguous input fragments into
   densely packed output words. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ;;
    INC LR6 3 ;;
batch:
{% set width = out0_d3 %}
{% set chunks = (in0_d2 + 127) // 128 %}
{% for head in range(out0_d1) %}
    SET LR14 LR5 ; SET LR13 CR0 ; SET LR10 CR0 ;;
    DEC LR10 1 ; SET LR3 CR0 ;;
row_{{ head }}:
{% for chunk in range((head * width) // 128, ((head + 1) * width + 127) // 128) %}
{% set a = [head * width, chunk * 128] | max %}
{% set b = [(head + 1) * width, (chunk + 1) * 128] | min %}
    SET LR8 LR14 ; SET LR9 CR0 ; SET LR12 CR0 ;;
    INC LR8 {{ chunk }} ; SET LR11 CR0 ;;
    INC LR11 {{ b - a - 1 }} ;;
    {% if a - chunk * 128 == 0 %}DEC LR9 1{% else %}INC LR9 {{ a - chunk * 128 - 1 }}{% endif %} ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
gather_{{ head }}_{{ chunk }}:
    MULT.EE LR9 {{ cr.coefficient_small if out0_d3 <= 40 else cr.coefficient }} 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR10 {{ cr.one }}.L ; INC LR9 1 ; INC LR10 1 ; BNE LR10 {{ cr.last_lane }} no_store_{{ head }}_{{ chunk }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; SET LR10 CR0 ;;
    INC LR1 1 ; DEC LR10 1 ;;
no_store_{{ head }}_{{ chunk }}:
    INC LR12 1 ; BLT.S LR12 LR11 gather_{{ head }}_{{ chunk }} ;;
{% endfor %}
    ADD LR14 LR14 {{ cr.chunks }} ; INC LR13 1 ; INC LR3 1 ; BNE LR3 LR6 row_continue_{{ head }} ;;
{% if (4 * width) % 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endif %}
{% if ((4 * width + 127) // 128) % 2 %}
    INC LR1 1 ;;
{% endif %}
    SET LR3 CR0 ; SET LR10 CR0 ;;
    DEC LR10 1 ;;
row_continue_{{ head }}:
    BLT.S LR13 {{ cr.spatial_last }} row_{{ head }} ;;
{% if out0_d2 % 4 %}
{% if ((out0_d2 % 4) * width) % 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endif %}
{% set used = ((out0_d2 % 4) * width + 127) // 128 %}
{% set allocated = ((4 * width + 255) // 256) * 2 %}
{% if allocated > used %}    INC LR1 {{ allocated - used }} ;; {% endif %}
{% endif %}
{% endfor %}
    ADD LR5 LR5 {{ cr.plane }} ; INC LR4 1 ; BLT.S LR4 {{ cr.batches }} batch ;;
    HALT ;;
