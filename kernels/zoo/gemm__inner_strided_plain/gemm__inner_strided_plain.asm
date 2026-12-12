{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set aligned = s0_k % in0_d3 == 0 %}
{% set chunks = s0_k // in0_d3 %}
{% set unroll_chunks = aligned and chunks <= 32 %}
{% macro mac(prefetch=true, extra='') %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ full }} {{ qi }} ; ACC.ADD{% if prefetch %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endif %}{{ extra }} ;;
{% endmacro %}
{% macro finish(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR3 CR0 ; SET LR10 {{ cr.positions }} ;;
position:
    SUB LR4 LR0 CR1 ; SET LR8 {{ cr.tiles }} ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR5 LR2 ; SET LR7 {{ cr.s0_k }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
{% macro load_chunk() %}
    LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR5 1 ; SUB LR6 LR0 CR1 ;;
{% endmacro %}
{% if unroll_chunks %}
{% for i in range(chunks) %}
    {{ load_chunk() }}
{% if in0_d3 > 1 %}
lane_{{ i }}:
    {{ mac(true, ' ; INC LR6 1 ; BLT.S LR6 ' ~ cr.last_lane ~ ' lane_' ~ i) }}
{% endif %}
{% if i < chunks - 1 %}
    {{ mac(true, ' ; INC LR6 1') }}
{% endif %}
{% endfor %}
{% elif aligned %}
chunk:
    {{ load_chunk() }}
    {% if in0_d3 > 1 %}
lane:
    {{ mac(true, ' ; INC LR6 1 ; BLT.S LR6 ' ~ cr.last_lane ~ ' lane') }}
    {% endif %}
    SUB LR7 LR7 {{ cr.in0_d3 }} ; BEQ LR7 {{ cr.in0_d3 }} final_mac ;;
    {{ mac(true, ' ; INC LR6 1 ; B chunk') }}
{% else %}
    SUB LR6 LR3 CR1 ;;
load_input:
    LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR5 1 ;;
lane:
    DEC LR7 1 ; BEQ LR7 CR1 final_mac ;;
    {{ mac(true, ' ; INC LR6 1 ; BLT.S LR6 ' ~ cr.last_lane ~ ' lane') }}
    SUB LR6 LR0 CR1 ; B load_input ;;
{% endif %}
{% if not unroll_chunks %}
final_mac:
{% endif %}
    {{ mac(false, ' ; INC LR6 1 ; LD.MULT R0 LR1 ' ~ cr.in1) }}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD ;;
{% if s0_n % 128 %}
    BEQ LR8 CR1 tail ;;
    {{ finish(cr.full) }}
    B advance ;;
tail:
    {{ finish(cr.tail) }}
advance:
{% else %}
    {{ finish(cr.full) }}
{% endif %}
    INC LR1 1 ; DEC LR8 1 ; BNE LR8 CR1 tile ;;
{% if aligned %}
    SET LR2 LR5 ; DEC LR10 1 ; BNE LR10 CR1 position ;;
{% else %}
    SUB LR2 LR5 CR1 ; ADD LR3 LR6 CR1 ; DEC LR10 1 ; BEQ LR10 CR1 done ;;
    BLT.S LR3 {{ cr.in0_d3 }} position ;;
    SET LR3 CR0 ; INC LR2 1 ; B position ;;
done:
{% endif %}
    HALT ;;
