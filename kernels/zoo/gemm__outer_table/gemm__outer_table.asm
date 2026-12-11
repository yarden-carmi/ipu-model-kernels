    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR0 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ; INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR4 1 ; DEC LR5 1 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% for chunk in range((s0_k + 127) // 128) %}
    SET LR2 CR0 ;;
    {% if chunk %} INC LR2 {{ chunk }} ;; {% endif %} LD.MULT R0 LR2 {{ cr.in0 }} ;;
    SET LR3 CR0 ;;
tap_{{ chunk }}:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    INC LR3 1 ;;
    SET LR8 CR0 ;;
    INC LR8 {{ [128, s0_k - chunk * 128] | min }} ;;
    BLT.S LR3 LR8 tap_{{ chunk }} ;;
{% endfor %}
    SET LR9 CR0 ; LD.MULT R0 LR9 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    INC LR9 1 ; LD.MULT R0 LR9 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    SET LR10 {{ cr.tiles }} ;;
    ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.gate }} LR10 ;;
    LD.MULT R0 LR10 {{ cr.gate }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    SET LR9 CR0 ; LD.MULT R0 LR9 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_in1 }}.L {{ cr.gate }} LR5 ; INC LR5 1 ;;
    SET LR8 {{ cr.tiles }} ;;
    DEC LR8 1 ;;
    BLT.S LR5 LR8 tile ;;
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR11 CR0 ;;
    DEC LR5 1 ;;
{% if s0_n <= 128 %}
    LD.MULT R0 LR0 {{ cr.gate }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR0 ;;
{% if in1_d0 * in1_d2 * in1_d3 > 1 %}
    SET LR12 {{ cr.pixels }} ;;
    DEC LR12 2 ;;
pixel_fast:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR11 1 ; LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR0 ; BLT.S LR11 LR12 pixel_fast ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% else %}
pixel:
    SET LR7 CR0 ;;
pixel_tile:
    LD.MULT R0 LR7 {{ cr.gate }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    INC LR7 1 ;;
    BEQ LR7 {{ cr.tiles }} pixel_tail ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B pixel_next ;;
pixel_tail:
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
pixel_next:
    INC LR11 1 ;;
    BLT.S LR7 {{ cr.tiles }} pixel_tile ;;
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.pixels }} pixel ;;
{% endif %}
    HALT ;;
