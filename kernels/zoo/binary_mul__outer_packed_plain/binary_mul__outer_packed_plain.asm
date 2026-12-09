{% macro row(ds, coeff) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.fp_hi }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_lo }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 {{ coeff }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
{% macro fast_row(ds) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    BNE {{ cr.chunks }} CR1 large_group ;;
group:
    SET LR3 CR1 ; BEQ {{ cr.chunks }} CR1 tail ;;
chunk:
    {{ row(cr.full ~ '.L', cr.nx_scale) }}
    INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.last_chunk }} chunk ;;
tail:
    {{ row(cr.valid ~ '.L', cr.nx_scale) }}
    INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.last_group }} group ;;
    HALT ;;
large_group:
    SET LR3 CR1 ;;
large_chunk:
    {{ fast_row(cr.full ~ '.L') }}
    INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.last_chunk }} large_chunk ;;
    {{ fast_row(cr.valid ~ '.L') }}
    INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.last_group }} large_group ;;
    HALT ;;
stream_setup:
    LD.MULT R0 LR0 {{ cr.in0 }} ; BEQ {{ cr.last_group }} CR0 single ;;
    DEC LR1 1 ;;
stream:
    MULT.VE LR0 {{ cr.fp_hi }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_lo }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; BLT.S LR2 {{ cr.penultimate }} stream ;;
    MULT.VE LR0 {{ cr.fp_hi }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_lo }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
single:
    {{ row(cr.valid ~ '.L', cr.nx_scale) }}
    HALT ;;
