{% macro row(ds) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
{% macro stream(ds, prefetch, control) %}
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 {% if prefetch %}; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 {% endif %}{% if control %}; {{ control }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR1 ;;
    INC LR4 1 ;;
    BEQ {{ cr.chunks }} LR4 stream_setup ;;
group:
    SET LR3 CR0 ; BEQ {{ cr.chunks }} CR1 tail ;;
chunk:
    {{ row(cr.ds_pair ~ '.H') }}
    INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.chunk_limit }} chunk ;;
tail:
    {{ row(cr.ds_pair ~ '.L') }}
    INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.group_limit }} group ;;
    HALT ;;
stream_setup:
    LD.MULT R0 LR0 {{ cr.in0 }} ; DEC LR1 1 ; SET LR3 CR0 ; BEQ {{ cr.groups }} CR1 stream_last ;;
stream_loop:
    {{ stream(cr.ds_pair ~ '.H', true, '') }}
    {{ stream(cr.ds_pair ~ '.L', true, 'INC LR3 1 ; BLT.S LR3 ' ~ cr.stream_limit ~ ' stream_loop') }}
stream_last:
    {{ stream(cr.ds_pair ~ '.H', true, '') }}
    {{ stream(cr.ds_pair ~ '.L', false, '') }}
    HALT ;;
