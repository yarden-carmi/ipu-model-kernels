{% set blocks = (in0_d2 + 127) // 128 %}
{% if k == 2 and padding == 0 and stride == 2 and in0_d2 % 2 == 0 and out0_d3 <= 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR9 CR0 ; DEC LR3 1 ;;
fast_channel:
    SET LR2 CR0 ; SET LR4 CR0 ; SET LR8 CR0 ;;
fast_row:
    ADD LR11 LR1 LR8 ; SET LR6 CR0 ; SET LR15 CR0 ;;
    DEC LR6 1 ; SET LR10 LR2 ; DEC LR11 {{ blocks }} ;;
    INC LR10 1 ;;
fast_column:
    LD.MULT R0 LR11 {{ cr.in0 }} ; INC LR11 {{ blocks }} ;;
    LD.MULT R1 LR11 {{ cr.in0 }} ; INC LR11 {{ blocks }} ;;
    MULT.EE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR6 {{ cr.full }}.L ; INC LR6 1 ;;
    MULT.EE LR10 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.full }}.L ;;
    SET LR12 LR2 ;;
    INC LR12 128 ;;
    MULT.EE LR12 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.full }}.L ;;
    INC LR12 1 ;;
    MULT.EE LR12 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.full }}.L ; INC LR15 1 ; BLT.S LR15 {{ cr.outwidth }} fast_column ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    INC LR4 1 ; INC LR2 2 ;;
    SET LR12 CR0 ;;
    INC LR12 128 ;;
    BLT.S LR2 LR12 fast_no_chunk ;;
    SET LR2 CR0 ; INC LR8 1 ;;
fast_no_chunk:
    BLT.S LR4 {{ cr.outheight }} fast_row ;;
    ADD LR1 LR1 {{ cr.plane }} ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.channel_count }} fast_channel ;;
    HALT ;;
{% else %}
{% macro address() %}
    SET LR11 LR1 ; SET LR12 LR7 ; SET LR14 LR10 ;;
    {% for bit in range(blocks.bit_length()) %}
    {% if (blocks // (2 ** bit)) % 2 %}ADD LR11 LR11 LR12 ;;{% endif %}
    {% if not loop.last %}ADD LR12 LR12 LR12 ;;{% endif %}
    {% endfor %}
    SET LR12 CR0 ;;
    INC LR12 128 ;;
address_chunk_{{ caller() }}:
    BLT.S LR14 LR12 address_done_{{ caller() }} ;;
    DEC LR14 128 ; INC LR11 1 ;;
    BEQ LR0 LR0 address_chunk_{{ caller() }} ;;
address_done_{{ caller() }}:
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ; SET LR9 CR0 ;;
channel:
    SET LR2 CR0 ; SET LR4 CR0 ;;
    {% if padding %}DEC LR2 {{ padding }} ;;{% endif %}
row:
    SET LR5 CR0 ; SET LR15 CR0 ; SET LR6 CR0 ;;
    DEC LR6 1 ;;
    {% if padding %}DEC LR5 {{ padding }} ;;{% endif %}
column:
    SET LR7 LR5 ; SET LR8 LR5 ; SET LR10 LR2 ;;
    INC LR8 {{ k }} ; SET LR13 LR2 ;;
    INC LR13 {{ k }} ;;
    BGE.S LR7 LR0 x_start_ok ;;
    SET LR7 CR0 ;;
x_start_ok:
    BGE.S {{ cr.width }} LR8 x_end_ok ;;
    SET LR8 {{ cr.width }} ;;
x_end_ok:
    BGE.S LR10 LR0 y_start_ok ;;
    SET LR10 CR0 ;;
y_start_ok:
    BGE.S {{ cr.height }} LR13 y_end_ok ;;
    SET LR13 {{ cr.height }} ;;
y_end_ok:
    {% call address() %}first{% endcall %}
    INC LR6 1 ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
    MULT.EE LR14 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR6 {{ cr.full }}.L ;;
    INC LR10 1 ;;
tap_loop:
    BLT.S LR10 LR13 tap_address ;;
    INC LR7 1 ;;
    BGE.S LR7 LR8 pixel_done ;;
    SET LR10 LR2 ;;
    BGE.S LR10 LR0 tap_address ;;
    SET LR10 CR0 ;;
tap_address:
    {% call address() %}next{% endcall %}
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    MULT.EE LR14 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR6 {{ cr.full }}.L ; INC LR10 1 ;;
    BEQ LR0 LR0 tap_loop ;;
pixel_done:
    INC LR15 1 ; INC LR5 {{ stride }} ;;
    {% if out0_d3 > 128 %}
    SET LR12 CR0 ;;
    INC LR12 127 ;;
    BLT.S LR6 LR12 no_full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR6 CR0 ;;
    DEC LR6 1 ;;
no_full_store:
    {% endif %}
    BLT.S LR15 {{ cr.outwidth }} column ;;
    {% if out0_d3 % 128 != 0 or out0_d3 <= 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    {% endif %}
    INC LR4 1 ; INC LR2 {{ stride }} ;;
    BLT.S LR4 {{ cr.outheight }} row ;;
    ADD LR1 LR1 {{ cr.plane }} ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.channel_count }} channel ;;
    HALT ;;
{% endif %}
