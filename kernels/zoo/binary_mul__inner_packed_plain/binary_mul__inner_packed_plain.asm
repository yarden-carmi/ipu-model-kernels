{% macro product() %}
    MULT.RC.VE LR0 {{ cr.fp_top }} 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
    DEC LR1 1 ; BGE.S LR0 {{ cr.last_row }} last ;;
loop:
    {{ product() }}
    MULT.RC.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.penultimate }} loop ;;
last:
    {{ product() }}
    MULT.RC.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
