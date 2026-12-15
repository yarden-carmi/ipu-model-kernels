    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR8 LR14 ; SET LR6 CR0 ; DEC LR5 1 ;;
    DEC LR6 1 ;;
row:
    SET LR4 CR0 ; SET LR11 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR2 LR6 ;;
{% for j in range((k + 127) // 128) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR3 CR0 ; SET LR9 CR0 ;;
    INC LR9 {{ [128, k - 128*j] | min - 1 }} ;;
lane_{{ j }}:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; BLT.S LR3 LR9 next_{{ j }} ;;
    B done_{{ j }} ;;
next_{{ j }}:
    INC LR3 1 ; B lane_{{ j }} ;;
done_{{ j }}:
{% endfor %}
    BEQ LR11 CR1 final_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    B tile_stored ;;
final_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
tile_stored:
    LD.MULT R0 LR5 {{ cr.out0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.residual }} LR5 ; DEC LR11 1 ; BNE LR11 CR1 tile ;;
    SET LR6 LR2 ; DEC LR8 1 ; BNE LR8 CR1 row ;;
{% set padding = out0_d0 * ((out0_d1 + 15) // 16) * ((out0_d2 * 16 + 127) // 128) - out0_d0 * out0_d1 * ((out0_d2 + 127) // 128) %}
{% if padding > 0 %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; SET LR11 CR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ;;
{% for x in range((padding - 1) // 127) %}
    INC LR11 127 ;;
{% endfor %}
    INC LR11 {{ (padding - 1) % 127 }} ;;
pad_out0:
    ACTIVATE.QUANTIZE identity {{ cr.one }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR11 1 ; BNE LR11 CR0 pad_out0 ;;
{% endif %}
    SET LR14 CR0 ;;
{% for x in range(((out1_d2 + 1) // 2) // 127) %}
    INC LR14 127 ;;
{% endfor %}
    INC LR14 {{ ((out1_d2 + 1) // 2) % 127 }} ;;
{% for h in range(in1_d1) %}
    SET LR2 CR0 ; SET LR5 CR0 ; SET LR11 CR0 ;;
    DEC LR2 1 ;;
    INC LR2 {{ h }} ;;
{% for x in range((h * (out1_d1 // in1_d1) * ((out1_d2 + 1) // 2)) // 127) %}
    INC LR5 127 ;;
{% endfor %}
    INC LR5 {{ (h * (out1_d1 // in1_d1) * ((out1_d2 + 1) // 2)) % 127 }} ;;
    DEC LR5 1 ;;
{% for x in range(((in1_d2 - 1) // 2 - 1) // 127) %}
    INC LR11 127 ;;
{% endfor %}
    INC LR11 {{ ((in1_d2 - 1) // 2 - 1) % 127 }} ; SET LR10 CR0 ;;
    INC LR10 2 ;;
copy_{{ h }}:
    INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.STRIDE 64 off on LR0 ; INC LR2 {{ in1_d1 }} ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.STRIDE 64 off on LR10 ; INC LR2 {{ in1_d1 - 1 }} ; SET LR9 LR5 ;;
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out1 }}.L {{ cr.out1 }} LR5 ; INC LR5 1 ; INC LR9 1 ;;
{% for r in range(1, out1_d1 // in1_d1) %}
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out1 }}.L {{ cr.out1 }} LR9 ; ADD LR9 LR9 LR14{% if loop.last %} ; DEC LR11 1 ; BNE LR11 CR0 copy_{{ h }}{% endif %} ;;
{% endfor %}
{% if out1_d1 // in1_d1 <= 1 %}
    DEC LR11 1 ; BNE LR11 CR0 copy_{{ h }} ;;
{% endif %}
    INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.STRIDE 64 off on LR0 ;;
    SET LR9 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    INC LR9 {{ (n - in1_d1 * in1_d3 + h * in1_d3) // 128 }} ; INC LR3 {{ (n - in1_d1 * in1_d3 + h * in1_d3) % 128 }} ; INC LR4 63 ; LD.MULT R0 LR9 {{ cr.out0 }} ;;
    SET LR11 CR0 ;;
    INC LR11 63 ;;
last_{{ h }}:
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; LD.MULT R0 LR9 {{ cr.residual }} ; INC LR4 1 ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM LR4 {{ cr.one }}.L ; LD.MULT R0 LR9 {{ cr.out0 }} ;;
    INC LR3 1 ; DEC LR11 1 ; BNE LR11 CR0 last_{{ h }} ;;
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out1 }}.L {{ cr.out1 }} LR5 ; INC LR5 1 ;;
    SET LR9 LR5 ;;
{% for r in range(1, out1_d1 // in1_d1) %}
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out1 }}.L {{ cr.out1 }} LR9 ; ADD LR9 LR9 LR14 ;;
{% endfor %}
{% endfor %}
    HALT ;;
