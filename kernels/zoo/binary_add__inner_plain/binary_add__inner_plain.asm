{% macro pixel(tag) %}
    SET LR8 LR5 ; SET LR10 CR0 ; SET LR4 LR3 ;;
    INC LR4 128 ;;
channel_{{tag}}:
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.one }}.L ; INC LR9 1 ; LD.MULT R1 LR8 {{ cr.in1 }} ;;
    MULT.EE LR4 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR9 {{ cr.one }}.L ; INC LR10 1 ; ADD LR8 LR8 {{ cr.plane }} ; BLT.S LR10 {{ cr.channels }} channel_{{tag}} ;;
    INC LR3 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR11 CR0 ;;
batch:
    SET LR12 CR0 ;;
height:
{% for block in range((out0_d3 + 127) // 128) %}
    SET LR3 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR14 {{ ([128, out0_d3 - block * 128] | min) // 4 - 1 }} ;;
width_{{block}}:
    SET LR9 CR0 ;; DEC LR9 1 ;;
{% for p in range(4) %}
    {{ pixel(block ~ '_' ~ p) }}
{% endfor %}
    SET LR2 LR1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR13 1 ; BLT.S LR13 LR14 width_{{block}} ;;
    INC LR5 1 ;;
{% endfor %}
    INC LR12 1 ; BLT.S LR12 {{ cr.height }} height ;;
    ADD LR5 LR5 {{ cr.batch_skip }} ; INC LR11 1 ; BLT.S LR11 {{ cr.batch }} batch ;;
    HALT ;;
