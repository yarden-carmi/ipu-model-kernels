{% macro product(ds) %}
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; BEQ {{ cr.ds_pair }}.L {{ cr.ds_pair }}.H dense ;;
group:
    SET LR3 CR1 ; BEQ {{ cr.chunks }} CR1 tail ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ product(cr.ds_pair ~ '.H') }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.chunks }} chunk ;;
tail:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ product(cr.ds_pair ~ '.L') }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.groups }} group ;;
    HALT ;;
dense:
    LD.MULT R0 LR0 {{ cr.in0 }} ; BEQ LR1 {{ cr.last_row }} single ;;
    DEC LR1 1 ;;
loop:
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.penultimate }} loop ;;
    {{ product(cr.ds_pair ~ '.H') }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; HALT ;;
single:
    {{ product(cr.ds_pair ~ '.H') }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; HALT ;;
