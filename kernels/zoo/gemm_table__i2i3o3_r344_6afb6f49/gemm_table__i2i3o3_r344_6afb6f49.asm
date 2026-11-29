{# The packed input is the contiguous backing storage of the NCHW view.
   A tile spans four consecutive scanlines of one output channel. #}
{% macro load_low() %}
    INC LR2 1 ; LD.MULT R1 LR2 {{ cr.coeff }} ;;
{% endmacro %}
{% macro main_tap() %}
    MULT.RC.VE LR6 LR7 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; SET LR1 LR7 ;;
{% endmacro %}
{% macro low_tap() %}
    INC LR1 128 ; MULT.RC.VE LR6 LR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD
{%- endmacro %}
{% macro dot(label, last, limit) %}
    SET LR7 CR0 ;;
{% if last > 0 %}
{{ label }}:
    {{ main_tap() }}
    {{ low_tap() }} ; INC LR7 1 ; ADD LR4 LR4 {{ cr.step }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; BLT.S LR7 {{ limit }} {{ label }} ;;
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR9 CR0 ; SET LR2 CR0 ;;
{% for i in range(5) %}
    {% if i %}INC LR2 1 ; {% endif %} LD.LUT {{ i }} {{ cr.lut }} LR2 ;;
{% endfor %}
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
copy:
    MULT.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
    INC LR9 1 ;;
    BEQ LR9 {{ cr.copy_rows }} gemm_init ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ; B copy ;;

gemm_init:
    SET LR2 CR0 ; SET LR5 CR0 ;;
    INC LR5 128 ;;
channel:
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR3 {{ cr.tiles }} ;;
tile:
    LD.MULT R0 LR2 {{ cr.coeff }} ; SET LR4 LR11 ; SET LR6 LR12 ; SET LR8 LR15 ;;
    {{ load_low() }}
    MULT.EE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.coeff }} ;;
    MULT.EE LR5 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR2 1 ; LD.MULT R1 LR2 {{ cr.coeff }} ;;
    B tile_reload ;;

{% if m % 128 != 0 or 128 % (4 * out0_d3) != 0 %}
{# Use one shared tap loop for arbitrary intra-row offsets. #}
tile_reload:
    SET LR7 CR0 ; SET LR1 LR14 ; BEQ LR8 CR0 partial ;;
    SET LR1 LR5 ;;
    DEC LR1 1 ;;
partial:
    SET LR10 LR1 ;;
tap_load:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
{% if 128 % (4 * out0_d3) %}
    ADD LR1 LR6 {{ cr.tile }} ;;
    BLE.S LR1 LR5 tap_ready ;;
    SET LR1 LR4 ;;
    INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR5 ;;
tap_ready:
{% endif %}
    BEQ LR7 LR10 tap_last ;;
    {{ main_tap() }}
    {{ low_tap() }} ; ADD LR4 LR4 {{ cr.step }} ;;
    INC LR7 1 ; INC.MODP2 LR6 LR13 7 ;;
    BGE.S LR6 LR13 tap_load ;;
    INC LR4 1 ; B tap_load ;;
tap_last:
    BEQ LR8 CR0 store ;;
    {{ main_tap() }}
    {{ low_tap() }} ; ADD LR4 LR4 {{ cr.step }} ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.coeff }} ;;
    {{ load_low() }}
    INC.MODP2 LR6 LR13 7 ;;
    BGE.S LR6 LR13 next_group ;;
    INC LR4 1 ;;
next_group:
    DEC LR8 1 ; B tile_reload ;;
{% else %}
tile_reload:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; BEQ LR8 CR0 tail ;;
    SET LR10 LR5 ;;
    DEC LR10 2 ;;
    {{ dot('full_tap', 127, 'LR10') }}
    {{ main_tap() }}
    {{ low_tap() }} ; ADD LR4 LR4 {{ cr.step }} ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.coeff }} ;;
    INC LR2 1 ; LD.MULT R1 LR2 {{ cr.coeff }} ; DEC LR8 1 ; B tile_reload ;;
tail:
{% if (k - 1) % 128 > 0 %}
    SET LR10 LR14 ;;
    DEC LR10 1 ;;
{% endif %}
    {{ dot('tail_tap', (k - 1) % 128, 'LR10') }}
{% endif %}
store:
    {{ main_tap() }}
    {{ low_tap() }} ; ACTIVATE.QUANTIZE generic {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
    INC LR9 1 ; DEC LR3 1 ;;
    BEQ LR3 CR0 channel_end ;;
    DEC LR2 3 ;;
    SUB LR2 LR2 LR15 ; INC.MODP2 LR12 {{ cr.tile }} 7 ;;
    SUB LR2 LR2 LR15 ;;
    BGE.S LR12 {{ cr.tile }} tile ;;
    INC LR11 1 ; B tile ;;
channel_end:
    INC LR2 1 ; BLT.S LR9 {{ cr.out_rows }} channel ;;
    HALT ;;
