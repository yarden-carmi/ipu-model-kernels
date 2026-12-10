{% macro product(coefficient, acc, ds) %}
    MULT.VE LR0 {{ coefficient }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.{{ acc }} ;;
{% endmacro %}
{% macro row(ds) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ product(cr.fp_top, 'ADD.FIRST', ds) }}
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
packed_loop:
    SET LR4 {{ cr.indices }} ; SET LR5 LR10 ; SET LR6 {{ cr.indices }} ;;
    SET LR7 LR10 ;;
{% for r in range(2) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    INC LR1 1 ;;
{% for j in range(4) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 {% if not loop.first %}; ADDBI LRD4 8 ; ADDBI LRD6 8{% endif %} ;;
{% endfor %}
    {% if not loop.last %}SET LR4 {{ cr.indices }} ; SET LR5 LR10 ; ADDBI LRD6 8 ;;{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; BLT.S LR2 LR11 packed_loop ;;
    HALT ;;
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ;;
batch:
    SET LR6 CR0 ; SET LR7 LR4 ; SET LR8 LR5 ;;
channel:
    SET LR1 LR7 ; SET LR2 LR8 ; SET LR9 CR0 ; BEQ {{ cr.ds_pair }}.L {{ cr.ds_pair }}.H dense ;;
group:
    SET LR10 CR1 ; BEQ {{ cr.chunks }} CR1 tail ;;
    INC LR10 1 ;;
chunk:
    {{ row(cr.ds_pair ~ '.H') }}
    INC LR1 1 ; INC LR2 1 ; INC LR10 1 ; BLT.S LR10 {{ cr.chunks }} chunk ;;
tail:
    {{ row(cr.ds_pair ~ '.L') }}
    INC LR1 1 ; INC LR2 1 ; INC LR9 1 ; BLT.S LR9 LR14 group ;;
    BEQ CR0 CR0 channel_end ;;
dense:
    LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ {{ cr.plane }} CR1 dense_single ;;
    DEC LR2 1 ;;
dense_loop:
    {{ product(cr.fp_top, 'ADD.FIRST', cr.ds_pair ~ '.H') }}
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2
    ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 ; INC LR9 1 ; BLT.S LR9 {{ cr.plane_penultimate }} dense_loop ;;
    INC LR2 1 ;;
dense_single:
    {{ product(cr.fp_top, 'ADD.FIRST', cr.ds_pair ~ '.H') }}
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
channel_end:
    ADD LR7 LR7 {{ cr.plane }} ; ADD LR8 LR8 {{ cr.out_channel }} ; INC LR6 1 ; BLT.S LR6 LR13 channel ;;
    ADD LR4 LR4 {{ cr.in_batch }} ; ADD LR5 LR5 {{ cr.plane }} ; INC LR3 1 ; BLT.S LR3 LR12 batch ;;
    HALT ;;
