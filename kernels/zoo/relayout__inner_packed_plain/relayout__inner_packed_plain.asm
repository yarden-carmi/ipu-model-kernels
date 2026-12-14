{# Both ports pack the same two spatial items per row (width <= 64). #}
{% macro copy(ds, next) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR1 1 {{next}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR3 CR0 ;;
{% if in0_d2 % 2 == 0 %}
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
{% if in0_d0 * in0_d1 * (in0_d2 // 2) > 1 %}
stream:
    {{ copy(cr.pair_ds, '; LD.MULT.CYCLIC LR1 ' ~ cr.in0 ~ ' LR0 ; BLT.S LR1 ' ~ lr.stream_limit ~ ' stream') }}
{% endif %}
    {{ copy(cr.pair_ds, '') }}
{% else %}
plane:
    SET LR4 CR0 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
{% if in0_d2 > 1 %}
pairs:
    {{ copy(cr.pair_ds, '; INC LR4 1 ; LD.MULT.CYCLIC LR1 ' ~ cr.in0 ~ ' LR0 ; BLT.S LR4 ' ~ lr.pair_limit ~ ' pairs') }}
{% endif %}
    {{ copy(cr.single_ds, '; INC LR3 1 ; BLT.S LR3 ' ~ lr.plane_limit ~ ' plane') }}
{% endif %}
    HALT ;;
