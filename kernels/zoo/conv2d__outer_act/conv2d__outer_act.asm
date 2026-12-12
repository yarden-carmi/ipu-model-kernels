{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.store_ds ~ '.L' %}
{% set ib = (in0_d1 + 127) // 128 %}
{% set digits = 1 + stride // 2 %}
{# Load the next channel block or tap while reducing the current one. #}
{% macro product(ahead) %}
    LD.MULT R0 LR10 {{ cr.weights }} ;;
{% if digits == 2 %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR7 {{ full }} ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.weights }} ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR7 {{ full }} ; INC LR11 1 ; INC LR10 1 {% if ahead %}; LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR0 {% endif %};;
{% endmacro %}
{% macro dot(kx) %}
    BLT.S LR13 CR0 skip_{{ kx }} ;;
    BGE.S LR13 {{ cr.input_bounds }}.H skip_{{ kx }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR0 ;;
{% for block in range(ib) %}
    {{ product(not loop.last) }}
{% endfor %}
    B next_{{ kx }} ;;
skip_{{ kx }}:
    INC LR11 {{ ib }} ; INC LR10 {{ ib * digits }} ;;
next_{{ kx }}:
{% if kx + 1 < kw %}
    INC LR13 1 ;;
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR12 CR0 ; SET LR3 CR0 ;;
    INC LR12 128 ; DEC LR1 1 ;;
channel:
    SET LR4 CR0 ; SET LR15 CR0 ; SET LR7 CR0 ;;
{% if padding %}
    DEC LR4 {{ padding }} ; DEC LR15 {{ padding * ib }} ;;
{% for i in range(padding) %}
    SUB LR15 LR15 {{ cr.input_steps }}.L ;;
{% endfor %}
{% endif %}
scanline:
    SET LR5 CR0 ; SET LR6 LR15 ;;
{% if padding %}
    DEC LR5 {{ padding }} ;;
{% endif %}
pixel:
    SET LR10 LR3 ; SET LR8 LR4 ; SET LR9 LR6 ;;
    SET LR14 LR4 ; LD.MULT R0 LR10 {{ cr.weights }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR7 {{ cr.tap_steps }}.L ; LD.MULT R0 LR10 {{ cr.weights }} ; INC LR10 1 ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR7 {{ cr.tap_steps }}.L ; {% if kh > 1 %}INC LR14 {{ kh - 1 }} ;{% endif %} INC LR10 1 ;;
kernel_row:
    BLT.S LR8 CR0 skip_row ;;
    BGE.S LR8 {{ cr.input_bounds }}.L skip_row ;;
    SET LR11 LR9 ; SET LR13 LR5 ;;
{% if padding == 0 or in0_d3 >= kw %}
{% if padding %}
    BLT.S LR5 CR0 horizontal_edge ;;
    BGE.S LR5 {{ cr.x_interior }} horizontal_edge ;;
{% endif %}
    LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR0 ;;
{% for bucket in range(kw * ib) %}
    {{ product(not loop.last) }}
{% endfor %}
    B next_row ;;
{% endif %}
{% if padding or in0_d3 < kw %}
horizontal_edge:
{% for kx in range(kw) %}
    {{ dot(kx) }}
{% endfor %}
    B next_row ;;
{% endif %}
skip_row:
    ADD LR10 LR10 {{ cr.tap_steps }}.H ;;
next_row:
    INC LR8 1 ; ADD LR9 LR9 {{ cr.input_steps }}.L ; BLT.S LR8 LR14 kernel_row ;;
    INC LR7 1 ; INC LR5 {{ stride }} ; INC LR6 {{ stride * ib }} ;;
    BLT.S LR7 LR12 next_pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR7 CR0 ;;
next_pixel:
    BLT.S LR5 {{ cr.output_bounds }}.H pixel ;;
    INC LR4 {{ stride }} ; ADD LR15 LR15 {{ cr.input_steps }}.H ; BLT.S LR4 {{ cr.output_bounds }}.L scanline ;;
{% if (out0_d2 * out0_d3) % 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.store_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endif %}
    ADD LR3 LR3 {{ cr.channel_weights }} ; INC LR2 1 ; BLT.S LR2 {{ cr.channel_count }} channel ;;
    HALT ;;
