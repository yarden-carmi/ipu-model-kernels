{# Gather channels from input rows into each output row. #}
{% macro gather(name, count, limit, ds) %}
    SET LR7 CR0 ;;
    DEC LR7 1 ;;
    LD.MULT R0 LR8 {{cr.in0}} ; ADD LR8 LR8 {{cr.chunks}} ;;
{% if count > 1 and count <= 16 %}
{% for i in range(count - 1) %}
    MULT.EE LR5 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; LD.MULT R0 LR8 {{cr.in0}} ; ADD LR8 LR8 {{cr.chunks}} ; INC LR7 1 ;;
{% endfor %}
{% elif count > 1 %}
{{name}}:
    MULT.EE LR5 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; LD.MULT R0 LR8 {{cr.in0}} ; ADD LR8 LR8 {{cr.chunks}} ; INC LR7 1 ; BLT.S LR7 {{limit}} {{name}} ;;
{% endif %}
    MULT.EE LR5 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE identity {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endmacro %}
{% macro pixels(name, limit) %}
    SET LR5 CR0 ;;
pixel_{{name}}:
    SUB LR8 LR1 {{cr.chunks}} ; SET LR9 CR0 ;;
{% if in0_d1 >= 128 %}
channels_{{name}}:
    {{ gather('element_' ~ name, 128, 'LR10', cr.full) }}
    INC LR9 1 ; BLT.S LR9 {{cr.channel_chunks_limit}} channels_{{name}} ;;
{% endif %}
{% if in0_d1 % 128 %}
    {{ gather('tail_' ~ name, in0_d1 % 128, lr.tail_limit, cr.tail) }}
{% endif %}
    INC LR5 1 ; BLT.S LR5 {{limit}} pixel_{{name}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ; DEC LR2 1 ; SET LR10 CR0 ;;
    INC LR10 125 ;;
batch:
    SET LR1 LR12 ; SET LR3 CR0 ;;
{% if in0_d2 > 128 %}
chunk_loop:
    {{ pixels('full', lr.full_limit) }}
    INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{cr.pixel_chunks_limit}} chunk_loop ;;
{% endif %}
    {{ pixels('last', cr.last_pixel_limit) }}
    ADD LR12 LR12 {{cr.batch_step}} ; INC LR11 1 ; BLT.S LR11 {{cr.batch_limit}} batch ;;
    HALT ;;
