{% macro lut(name) %}
    SET LR0 CR0 ;;
    DEC LR0 1 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ name }} LR0 ; INC LR0 1 ;;
    {% endfor %}
{% endmacro %}
    {{ lut(cr.lut_exp2) }}
    SET LR0 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    {{ lut(cr.lut_rsqrt) }}
    SET LR0 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.ds_pair }}.L ;;
    ACTIVATE.QUANTIZE rsqrt {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR1 1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ; BEQ {{ cr.ds_full }}.L {{ cr.ds_tail }}.L dense ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
partial_loop:
    INC LR4 1 ; BEQ LR4 {{ cr.chunks }} partial_last ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR3 1 ; B partial_loop ;;
partial_last:
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR5 1 ; BEQ LR5 {{ cr.groups }} finish ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR3 1 ; SET LR4 CR0 ; B partial_loop ;;
dense:
    BGE.S LR0 {{ cr.last }} dense_last ;;
dense_loop:
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.penultimate }} dense_loop ;;
dense_last:
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
finish:
    ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
