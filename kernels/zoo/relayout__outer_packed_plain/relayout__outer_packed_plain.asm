{# The two handed layouts coincide: stream physical rows unchanged. #}
{% if in0_d0 == 4 and in0_d1 <= 32 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR8 CR0 ; DEC LR1 1 ; DEC LR2 1 ;;
copy_short:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.zero_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.width_limit }} copy_short ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR8 CR0 ; DEC LR2 1 ; DEC LR1 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
{% if in0_d2 * ((in0_d1 + 63) // 64) * ((in0_d0 * 64 + 127) // 128) > 1 %}
copy_rows:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.pipe_end }} copy_rows ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    HALT ;;
{% endif %}
