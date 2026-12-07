{% macro row(ds) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
{% macro copyrow(ds, control, prefetch=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    {% if prefetch %}; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }}{% endif %}
    ; {{ control }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    BNE {{ cr.full_lanes }} CR0 identity_dispatch ;;
group:
    SET LR3 CR1 ;;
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
