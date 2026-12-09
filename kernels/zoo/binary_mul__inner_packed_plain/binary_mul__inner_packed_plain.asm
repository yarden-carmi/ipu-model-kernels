{% macro product(coefficient, acc, ds) %}
    MULT.VE LR0 {{ coefficient }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.{{ acc }} ;;
{% endmacro %}
{% macro row(ds) %}
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    {{ product(cr.fp_top, 'ADD.FIRST', ds) }}
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; INC LR4 1 ; INC LR1 1 ;;
{% endmacro %}
    BNE LR15 CR0 packed_setup ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR1 1 ;;
channel:
    SET LR5 CR0 ; SET LR6 LR3 ;;
batch:
    SET LR4 LR6 ; SET LR7 CR0 ; BEQ {{ cr.chunks }} CR1 stream_setup ;;
row_loop:
    SET LR8 CR1 ; BEQ {{ cr.chunks }} CR1 tail ;;
chunk:
    {{ row(cr.ds_pair ~ '.H') }}
    INC LR8 1 ; BLT.S LR8 {{ cr.chunks_last }} chunk ;;
tail:
    {{ row(cr.ds_pair ~ '.L') }}
    ADD LR7 LR7 {{ cr.chunks }} ; BLT.S LR7 {{ cr.plane_last }} row_loop ;;
batch_done:
    ADD LR6 LR6 {{ cr.batch }} ; INC LR5 1 ; BLT.S LR5 {{ cr.n_last }} batch ;;
    ADD LR3 LR3 LR7 ; INC LR2 1 ; BLT.S LR2 {{ cr.c_last }} channel ;;
    HALT ;;
stream_setup:
    DEC LR4 1 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; SET LR8 {{ cr.plane_last }} ; BEQ {{ cr.plane_last }} CR0 stream_last ;;
    DEC LR8 1 ;;
stream:
    {{ product(cr.fp_top, 'ADD.FIRST', cr.ds_pair ~ '.L') }}
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.SUB
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; INC LR1 1 ; INC LR7 1 ; BLT.S LR7 LR8 stream ;;
stream_last:
    {{ product(cr.fp_top, 'ADD.FIRST', cr.ds_pair ~ '.L') }}
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.SUB
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR7 1 ; B batch_done ;;
packed_setup:
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR1 1 ;;
packed_loop:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BNE {{ cr.qf_in0 }} {{ cr.qf_out0 }} packed_scaled ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR3 1 ;;
    BEQ LR3 LR13 packed_next ;;
    MULT.RC.VE LR12 CR1 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR3 1 ; B packed_next ;;
packed_scaled:
    MULT.RC.VE LR0 {{ cr.fp_top }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.SUB
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR3 1 ;;
    BEQ LR3 LR13 packed_next ;;
    MULT.RC.VE LR12 {{ cr.fp_top }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR12 {{ cr.fp_base }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.SUB
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR3 1 ;;
packed_next:
    BLT.S LR3 LR13 packed_continue ;;
    SET LR3 CR0 ;;
packed_continue:
    INC LR2 1 ; BLT.S LR2 LR14 packed_loop ;;
    HALT ;;
