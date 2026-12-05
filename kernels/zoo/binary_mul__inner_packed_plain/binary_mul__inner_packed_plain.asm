{% macro product(coefficient, acc, ds) %}
    MULT.VE LR0 {{ coefficient }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.{{ acc }}
{% endmacro %}

{% macro row(ds, branch) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ product(cr.fp_top, 'ADD.FIRST', ds) }} ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ;;
    {{ product(cr.fp_base, 'SUB', ds) }} ;;
    {{ product(cr.nx_scale, 'ADD', ds) }}
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2{% if branch %} ; {{ branch }}{% endif %} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    BEQ {{ cr.loop_end }} CR0 lastgroup ;;
group:
    SET LR3 CR1 ; BEQ {{ cr.chunks }} CR1 tail ;;
chunk:
    {{ row(cr.ds_pair ~ '.H', 'BLT.S LR3 ' ~ cr.chunks ~ ' chunk') }}
tail:
    {{ row(cr.ds_pair ~ '.L', 'BLT.S LR1 ' ~ cr.loop_end ~ ' group') }}
lastgroup:
    SET LR3 CR1 ; BEQ {{ cr.chunks }} CR1 lasttail ;;
lastchunk:
    {{ row(cr.ds_pair ~ '.H', 'BLT.S LR3 ' ~ cr.chunks ~ ' lastchunk') }}
lasttail:
    {{ row(cr.ds_final ~ '.L', '') }}
    HALT ;;
