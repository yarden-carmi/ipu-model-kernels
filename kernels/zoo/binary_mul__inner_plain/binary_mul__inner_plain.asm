    SET LR14 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR7 CR0 ; LD.LUT 0 {{ cr.lut_exp2 }} LR7 ;;
{% for i in range(1,5) %}
    INC LR7 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR7 ;;
{% endfor %}
    MULT.VE LR14 CR0 0 LR14 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L {{ cr.scalar }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    MULT.VE LR14 {{ cr.fp_hi }} 0 LR14 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR14 {{ cr.fp_lo }} 0 LR14 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR14 {{ cr.nx_scale }} 0 LR14 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L {{ cr.scalar }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    INC LR7 124 ;;
    BNE LR15 LR7 loop ;;
    SET LR3 CR0 ; DEC LR1 1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ;;
    BGE.S LR0 {{ cr.limit }} fast_last ;;
fast_loop:
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR14 ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.looplimit }} fast_loop ;;
fast_last:
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
loop:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ; INC LR1 1 ;;
    BGE.S LR1 {{ cr.chunks }} last ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ;;
    B loop ;;
last:
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR1 CR0 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    INC LR0 1 ;;
    BLT.S LR0 {{ cr.rows }} loop ;;
    HALT ;;
