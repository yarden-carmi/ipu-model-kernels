{% macro product(ds) %}
    {% if in0_d3 == 512 %}
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB
    {% else %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; BEQ {{ cr.ds_pair }}.L {{ cr.ds_pair }}.H dense_setup ;;
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
group:
    SET LR3 CR0 ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR3 1 ;;
    BEQ LR3 {{ cr.chunks }} tail ;;
    {{ product(cr.ds_pair ~ '.H') }}
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR4 1 ; B chunk ;;
tail:
    {{ product(cr.ds_pair ~ '.L') }}
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR4 1 ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.groups }} group ;;
    HALT ;;
dense_setup:
    LD.MULT R0 LR0 {{ cr.in0 }} ; BEQ {{ cr.last_row }} CR0 dense_single ;;
    DEC LR1 1 ;;
dense_loop:
    {{ product(cr.ds_pair ~ '.H') }}
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.penultimate }} dense_loop ;;
    {{ product(cr.ds_pair ~ '.H') }}
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
dense_single:
    {{ product(cr.ds_pair ~ '.H') }}
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
