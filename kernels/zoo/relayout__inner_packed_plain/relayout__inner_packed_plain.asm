{% macro pixels(start, tag) %}
    SET LR3 CR0 ; SET LR6 CR0 ;;
    INC LR3 {{ start }} ;;
pixel_{{ tag }}:
    SET LR4 LR2 ; SET LR5 CR0 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% if in0_d1 > 1 %}
    DEC LR5 1 ;;
channel_{{ tag }}:
    MULT.EE LR3 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.one }}.L ; INC LR5 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ; ADD LR4 LR4 {{ cr.stride }} ; BLT.S LR5 {{ cr.channels_minus_two }} channel_{{ tag }} ;;
{% endif %}
    MULT.EE LR3 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.one }}.L ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR6 1 ;;
    INC LR3 1 ; BLT.S LR6 {{ cr.width }} pixel_{{ tag }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR9 {{ in0_d1 - 1 }} ; DEC LR1 1 ;;
batch:
{% if in0_d2 // 2 %}
    SET LR7 CR0 ;;
pair:
    {{ pixels(0, 'even') }}
    {{ pixels(in0_d3, 'odd') }}
    INC LR2 1 ; INC LR7 1 ; BLT.S LR7 {{ cr.pairs_last }} pair ;;
{% endif %}
{% if in0_d2 % 2 %}
    {{ pixels(0, 'last') }}
    INC LR2 1 ;;
{% endif %}
    ADD LR2 LR2 {{ cr.batch_skip }} ; INC LR8 1 ; BLT.S LR8 {{ cr.batch_last }} batch ;;
    HALT ;;
