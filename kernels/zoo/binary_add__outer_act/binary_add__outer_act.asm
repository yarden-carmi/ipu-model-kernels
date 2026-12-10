// Gather each spatial row of one channel directly from channel-major lanes.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR1 1 ; DEC LR2 1 ;;
    SET LR15 CR0 ;; INC LR15 127 ;;
    {% for i in range(0, out0_d0, 255) %}
    INC LR4 {{ [255, out0_d0 - i] | min }} ;;
    {% endfor %}
batch:
    SET LR6 CR0 ; SET LR7 LR3 ; SET LR8 CR0 ;;
channel:
    SET LR9 LR7 ; SET LR14 LR7 ; SET LR10 CR0 ;;
height_loop:
    SET LR11 LR2 ;;
    {% for h in range(2) %}
    SET LR13 LR14 ; LD.MULT R0 LR14 {{ cr.in0 }} ;;
    {% if out0_d3 > 32 %}SET LR12 CR0 ;;
width_loop_{{ h }}:
    {% endif %}
    {% for w in range(out0_d3 if out0_d3 <= 32 else 1) %}
    MULT.EE LR8 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.scalar }}.L ; INC LR11 1 ; LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.EE LR8 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR11 {{ cr.scalar }}.L ; ADD LR9 LR9 {{ cr.step }} {% if not loop.last or out0_d3 > 32 %}; ADD LR13 LR13 {{ cr.step }} ; LD.MULT R0 LR13 {{ cr.in0 }}{% elif out0_d2 % 2 == 0 or h == 1 %}; INC LR10 1 ; ADD LR14 LR14 {{ cr.row_step }}{% endif %} {% if out0_d3 > 32 %}; INC LR12 1 ; BLT.S LR12 {{ cr.width_limit }} width_loop_{{ h }}{% endif %} ;;
    {% endfor %}
    {% if h == 0 and out0_d2 % 2 %}
    BEQ LR10 {{ cr.height }} partial_store ;;
    {% endif %}
    {% if out0_d3 > 32 or (out0_d2 % 2 and h == 0) %}INC LR10 1 ; ADD LR14 LR14 {{ cr.row_step }} ;;{% endif %}
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; BLT.S LR10 {{ cr.height }} height_loop ;;
    {% if out0_d2 % 2 %}BEQ LR10 {{ cr.height }} height_loop ;;{% endif %}
    {% if out0_d2 % 2 %}B after_height ;;
partial_store:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
after_height:
    {% endif %}
    INC LR6 1 ; INC LR8 1 ; BLT.S LR8 LR15 channel_nowrap ;;
    SET LR8 CR0 ; INC LR7 1 ;;
channel_nowrap:
    BLT.S LR6 {{ cr.channels }} channel ;;
    INC LR5 1 ;;
    {% if out0_d0 > 1 %}
    {% for i in range(0, out0_d2 * out0_d3 * ((out0_d1 + 127) // 128), 255) %}
    INC LR3 {{ [255, out0_d2 * out0_d3 * ((out0_d1 + 127) // 128) - i] | min }} ;;
    {% endfor %}
    BLT.S LR5 LR4 batch ;;
    {% endif %}
    HALT ;;
