{# First draft: output-channel vectors, three weight digits per input. #}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR8 {{ cr.rows }} ; SET LR6 CR0 ; DEC LR5 1 ;;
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
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR11 1 ; BNE LR11 CR1 tile ;;
    SET LR6 LR2 ; DEC LR8 1 ; BNE LR8 CR1 row ;;
{% for h in range(in1_d1) %}
{% for rep in range(out1_d1 // in1_d1) %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR8 CR0 ;;
{% for x in range(in1_d2 // 127) %}
    INC LR8 127 ;;
{% endfor %}
    INC LR8 {{ in1_d2 % 127 }} ;;
    INC LR2 {{ h }} ;;
{% for x in range(((h * (out1_d1 // in1_d1) + rep) * out1_d2) // 127) %}
    INC LR3 127 ;;
{% endfor %}
    INC LR3 {{ ((h * (out1_d1 // in1_d1) + rep) * out1_d2) % 127 }} ;;
    DEC LR2 2 ; DEC LR3 1 ;;
    LD.MULT R0 LR2 {{ cr.in1 }} ; INC LR2 {{ in1_d1 }} ; DEC LR8 1 ;;
copy_{{ h }}_{{ rep }}:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.copytail }}.L {{ cr.qf_out1 }}.L {{ cr.out1 }} LR3 ; LD.MULT R0 LR2 {{ cr.in1 }} ; INC LR2 {{ in1_d1 }} ; INC LR3 1 ; DEC LR8 1 ; BNE LR8 CR1 copy_{{ h }}_{{ rep }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.copytail }}.L {{ cr.qf_out1 }}.L {{ cr.out1 }} LR3 ; INC LR3 1 ;;
    SET LR2 CR0 ;;
    INC LR2 {{ (n - 1) // 128 }} ;;
    LD.MULT R0 LR2 {{ cr.out0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.STRIDE 64 off {{ 'on' if h == 0 else 'on_inv' }} LR0 ;;
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.copytail }}.L {{ cr.qf_out1 }}.L {{ cr.out1 }} LR3 ; INC LR3 1 ;;
{% endfor %}
{% endfor %}
    HALT ;;
