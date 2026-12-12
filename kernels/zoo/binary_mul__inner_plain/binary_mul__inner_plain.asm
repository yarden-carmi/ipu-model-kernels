{% macro row(ds) %}
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    {% if out0_d2 == 256 %}
    MULT.VE LR14 {{ cr.fp_hi }} 0 LR14 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR14 {{ cr.fp_neg }} 0 LR14 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.VE LR14 {{ cr.nx_scale }} 0 LR14 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD
    {% else %}
    MULT.VE LR14 CR1 0 LR14 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    {% endif %}
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR0 1 ; INC LR1 1 ;;
{% endmacro %}
{% if in0_d0 == 1 and in0_d3 % 128 == 0 and out0_d2 == 256 %}
    SET LR14 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ; DEC LR1 1 ;;
stream:
    MULT.VE LR14 {{ cr.fp_hi }} 0 LR14 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR14 {{ cr.fp_neg }} 0 LR14 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.VE LR14 {{ cr.nx_scale }} 0 LR14 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; LD.MULT R0 LR0 {{ cr.in0 }} ; INC LR0 1 ; INC LR1 1 ; BLT.S LR1 LR9 stream ;;
    MULT.VE LR14 {{ cr.fp_hi }} 0 LR14 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR14 {{ cr.fp_neg }} 0 LR14 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.VE LR14 {{ cr.nx_scale }} 0 LR14 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
{% else %}
    SET LR14 CR0 ; SET LR0 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
batch:
    SET LR4 CR0 ; SET LR5 LR3 ;;
channel:
    SET LR1 LR5 ; SET LR6 CR0 ;;
    DEC LR1 1 ;;
height:
    SET LR7 CR1 ; BEQ {{ cr.chunks }} CR1 tail ;;
chunk:
    {{ row(cr.ds_pair ~ '.H') }}
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.chunks }} chunk ;;
tail:
    {{ row(cr.ds_pair ~ '.L') }}
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.height }} height ;;
    ADD LR5 LR5 LR8 ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.channels }} channel ;;
    ADD LR3 LR3 {{ cr.plane }} ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.batches }} batch ;;
    HALT ;;
{% endif %}
