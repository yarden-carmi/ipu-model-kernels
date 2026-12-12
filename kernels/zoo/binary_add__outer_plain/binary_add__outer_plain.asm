    SET LR0 CR0 ; SET LR15 CR0 ; SET LR4 CR0 ;;
    DEC LR4 1 ; SET LR9 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ;;
batch:
    SET LR3 LR15 ; SET LR1 CR0 ; SET LR8 CR0 ;;
channel:
    SET LR10 LR3 ; SET LR7 CR0 ;;
height:
    SET LR11 LR10 ; SET LR6 CR0 ; SET LR12 CR0 ;;
{% if out0_d3 <= 128 %}
    DEC LR12 1 ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
{% if out0_d3 > 2 %}
width_fast:
    MULT.EE LR1 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR12 {{ cr.masks }}.L ; INC LR12 1 ; ADD LR11 LR11 {{ cr.row_step }} ; LD.MULT R0 LR11 {{ cr.in0 }} ; BLT.S LR12 {{ cr.limits }}.H width_fast ;;
{% elif out0_d3 == 2 %}
    MULT.EE LR1 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR12 {{ cr.masks }}.L ; INC LR12 1 ; ADD LR11 LR11 {{ cr.row_step }} ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
{% endif %}
    MULT.EE LR1 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR12 {{ cr.masks }}.L ; INC LR12 1 ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.masks }}.H {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.masks }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR7 1 ; ADD LR10 LR10 {{ cr.blocks }} ;;
{% else %}
chunk:
    SET LR12 CR0 ;;
    DEC LR12 1 ;;
width:
    LD.MULT R0 LR11 {{ cr.in0 }} ; INC LR12 1 ;;
    MULT.EE LR1 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR12 {{ cr.masks }}.L ; ADD LR11 LR11 {{ cr.row_step }} ; INC LR6 1 ; BEQ LR6 {{ cr.hw }}.H tail ;;
    BLT.S LR12 {{ cr.limits }}.L width ;;
    INC LR4 1 ; LD.MULT R0 LR4 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; B chunk ;;
tail:
    INC LR4 1 ; LD.MULT R0 LR4 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.masks }}.H {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.masks }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR7 1 ; ADD LR10 LR10 {{ cr.blocks }} ;;
{% endif %}
    BLT.S LR7 {{ cr.hw }}.L height ;;
    INC LR8 1 ; INC LR1 1 ;;
    BLT.S LR1 LR2 nowrap ;;
    SET LR1 CR0 ; INC LR3 1 ;;
nowrap:
    BLT.S LR8 {{ cr.cb }}.L channel ;;
    INC LR9 1 ; ADD LR15 LR15 {{ cr.batch_step }} ;;
    BLT.S LR9 {{ cr.cb }}.H batch ;;
    HALT ;;
