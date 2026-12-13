{% macro product(coefficient, acc, ds) %}
    MULT.VE LR0 {{ coefficient }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.{{ acc }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR1 ; DEC LR1 1 ;;
batch:
    SET LR4 CR1 ; SET LR9 LR2 ;;
channel:
    SET LR5 CR1 ; SET LR6 LR2 ; BEQ {{ cr.chunks }} CR1 stream_setup ;;
pixel:
    SET LR7 CR1 ; SET LR8 LR6 ;;
chunk:
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    {{ product(cr.fp_top, 'ADD.FIRST', cr.ds_pair ~ '.H') }}
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    BEQ LR7 {{ cr.chunks }} last_chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR8 1 ; INC LR7 1 ; BLT.S LR7 {{ cr.chunks }} chunk ;;
last_chunk:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    ADD LR6 LR6 {{ cr.step }} ; INC LR5 1 ; BLT.S LR5 {{ cr.width }} pixel ;;
channel_done:
    ADD LR2 LR2 {{ cr.chunks }} ; INC LR4 1 ; BLT.S LR4 {{ cr.channels }} channel ;;
    ADD LR2 LR9 {{ cr.batchstep }} ; INC LR3 1 ; BLT.S LR3 {{ cr.groups }} batch ;;
    HALT ;;
stream_setup:
    INC LR5 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; BEQ {{ cr.width }} CR1 stream_single ;;
stream:
    {{ product(cr.fp_top, 'ADD.FIRST', cr.ds_pair ~ '.L') }}
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.SUB
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; ADD LR6 LR6 {{ cr.step }} ; LD.MULT R0 LR6 {{ cr.in0 }} ; INC LR1 1 ; INC LR5 1 ; BLT.S LR5 {{ cr.width }} stream ;;
stream_single:
    {{ product(cr.fp_top, 'ADD.FIRST', cr.ds_pair ~ '.L') }}
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.SUB
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    BEQ CR0 CR0 channel_done ;;
