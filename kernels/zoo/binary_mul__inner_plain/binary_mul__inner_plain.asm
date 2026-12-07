{% macro stream(ds, control, prefetch=false) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    {% if prefetch %}; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %}
    ; {{ control }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; BEQ {{ cr.fast }} CR1 fast_setup ;;
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
group:
    SET LR3 CR0 ;;
    BEQ LR3 {{ cr.chunk_last }} tail ;;
chunk:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.chunk_penultimate }} chunk ;;
tail:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.group_last }} group ;;
    HALT ;;
fast_setup:
    DEC LR1 1 ; SET LR3 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
fast_loop:
    {% for i in range(11) %}
    {{ stream(cr.ds_full ~ '.L', 'INC LR1 1', true) }}
    {% endfor %}
    {{ stream(cr.ds_tail ~ '.L', 'INC LR1 1 ; INC LR3 1 ; BLT.S LR3 ' ~ cr.fast_limit ~ ' fast_loop', true) }}
    {% for i in range(11) %}
    {{ stream(cr.ds_full ~ '.L', 'INC LR1 1', true) }}
    {% endfor %}
    {{ stream(cr.ds_tail ~ '.L', 'INC LR1 1 ; HALT') }}
