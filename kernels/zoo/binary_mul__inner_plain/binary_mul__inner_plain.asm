{% macro product(coefficient, acc, ds) %}
    MULT.VE LR0 {{ coefficient }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.{{ acc }} ;;
{% endmacro %}
{% macro row(ds) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ product(cr.fp_top, 'ADD.FIRST', ds) }}
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
{% macro copyrow(ds, control, prefetch=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    {% if prefetch %}; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }}{% endif %}
    ; {{ control }} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    BEQ {{ cr.ds_pair }}.L {{ cr.ds_pair }}.H dense ;;
    BEQ {{ cr.chunks }} CR1 identity_short_general ;;
    B identity_general ;;
identity_short_general:
    LD.MULT R0 LR0 {{ cr.in0 }} ; BEQ {{ cr.last_row }} CR0 identity_short_single ;;
    DEC LR1 1 ;;
identity_short_general_loop:
    {{ copyrow(cr.ds_pair ~ '.L', 'INC LR1 1 ; BLT.S LR2 ' ~ cr.penultimate ~ ' identity_short_general_loop', true) }}
    {{ copyrow(cr.ds_pair ~ '.L', 'INC LR1 1 ; HALT') }}
identity_short_single:
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; HALT ;;
identity_general:
    LD.MULT R0 LR0 {{ cr.in0 }} ; DEC LR1 1 ; SET LR4 CR0 ;;
identity_group:
    SET LR3 CR1 ;;
identity_chunk:
    BEQ LR3 {{ cr.chunks }} identity_tail ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; INC LR1 1 ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    INC LR3 1 ; B identity_chunk ;;
identity_tail:
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; INC LR1 1 ; INC LR2 1 ; INC LR4 1 ;;
    BEQ LR2 {{ cr.groups }} identity_done ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ; B identity_group ;;
identity_done:
    HALT ;;
    BEQ {{ cr.ds_pair }}.L {{ cr.ds_pair }}.H dense ;;
group:
    SET LR3 CR1 ; BEQ {{ cr.chunks }} CR1 partial_stream_setup ;;
    BEQ LR3 {{ cr.chunks }} tail ;;
chunk:
    {{ row(cr.ds_pair ~ '.H') }}
    INC LR1 1 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.chunks }} chunk ;;
tail:
    {{ row(cr.ds_pair ~ '.L') }}
    INC LR1 1 ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.groups }} group ;;
    HALT ;;
partial_stream_setup:
    LD.MULT R0 LR0 {{ cr.in0 }} ; BEQ LR1 {{ cr.last_row }} partial_single ;;
    DEC LR1 1 ;;
partial_stream:
    {{ product(cr.fp_top, 'ADD.FIRST', cr.ds_pair ~ '.L') }}
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.SUB
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.penultimate }} partial_stream ;;
    {{ product(cr.fp_top, 'ADD.FIRST', cr.ds_pair ~ '.L') }}
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.SUB
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
partial_single:
    {{ row(cr.ds_pair ~ '.L') }}
    HALT ;;
identity_dispatch:
    SET LR3 CR0 ; DEC LR1 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; BNE {{ cr.chunks }} CR1 identity_long_loop ;;
identity_short_loop:
    {% for i in range(15) %}
    {{ copyrow(cr.ds_pair ~ '.L', 'INC LR1 1', true) }}
    {% endfor %}
    {{ copyrow(cr.ds_pair ~ '.L', 'INC LR1 1 ; INC LR3 16 ; BLT.S LR3 ' ~ cr.full_lanes ~ ' identity_short_loop', true) }}
    {% for i in range(15) %}
    {{ copyrow(cr.ds_pair ~ '.L', 'INC LR1 1', true) }}
    {% endfor %}
    {{ copyrow(cr.ds_pair ~ '.L', 'INC LR1 1 ; HALT') }}
identity_long_loop:
    {% for i in range(11) %}
    {{ copyrow(cr.ds_pair ~ '.H', 'INC LR1 1', true) }}
    {% endfor %}
    {{ copyrow(cr.ds_pair ~ '.L', 'INC LR1 1 ; INC LR3 1 ; BLT.S LR3 ' ~ cr.full_lanes ~ ' identity_long_loop', true) }}
    {% for i in range(11) %}
    {{ copyrow(cr.ds_pair ~ '.H', 'INC LR1 1', true) }}
    {% endfor %}
    {{ copyrow(cr.ds_pair ~ '.L', 'INC LR1 1 ; HALT') }}
dense:
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    BEQ LR1 {{ cr.last_row }} dense_single ;;
    DEC LR1 1 ;;
dense_loop:
    {{ product(cr.fp_top, 'ADD.FIRST', cr.ds_pair ~ '.H') }}
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.penultimate }} dense_loop ;;
dense_last:
    {{ product(cr.fp_top, 'ADD.FIRST', cr.ds_pair ~ '.H') }}
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
dense_single:
    {{ product(cr.fp_top, 'ADD.FIRST', cr.ds_pair ~ '.H') }}
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
