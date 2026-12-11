{% macro copyrow(ds, control) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; INC LR1 1 ; {{ control }} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR3 CR0 ; BEQ {{ cr.last_group }} CR0 group ;;
    SET LR4 CR1 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    {% for n in range(1, 17) %}
    BEQ LR4 {{ cr.chunks }} stream_{{ n }} ; INC LR4 1 ;;
    {% endfor %}
    B group ;;

    {% set nextrow = 'INC LR2 1 ; LD.MULT R0 LR2 ' ~ cr.in0 %}
    {% for n in range(1, 17) %}
stream_{{ n }}:
    {% for i in range(n - 1) %}
    {{ copyrow(cr.ds_pair ~ '.H', nextrow) }}
    {% endfor %}
    {{ copyrow(cr.ds_pair ~ '.L', nextrow ~ ' ; INC LR3 1 ; BLT.S LR3 ' ~ cr.stream_limit ~ ' stream_' ~ n) }}
    B group ;;
    {% endfor %}

{# The final group uses the bounded loop so no prefetch crosses the tensor end.
   The same loop covers lengths outside the unrolled range. #}
group:
    SET LR4 CR1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; BEQ {{ cr.chunks }} CR1 tail ;;
chunk:
    {{ copyrow(cr.ds_pair ~ '.H', 'INC LR2 1 ; LD.MULT R0 LR2 ' ~ cr.in0 ~ ' ; INC LR4 1 ; BLT.S LR4 ' ~ cr.full_chunks ~ ' chunk') }}
tail:
    {{ copyrow(cr.ds_pair ~ '.L', 'INC LR2 1 ; INC LR3 1 ; BLT.S LR3 ' ~ cr.last_group ~ ' group') }}
    HALT ;;
