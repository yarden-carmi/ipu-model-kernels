{% macro copy(ds) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR1 1 ;;
{% endmacro %}
{% macro repeat(n, bound, ds, tag) %}
{% if n > 0 %}
    SET LR5 CR0 ;;
{{tag}}:
    {{copy(ds)}}
    INC LR5 1 ; BLT.S LR5 {{bound}} {{tag}} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT.CYCLIC LR0 {{cr.in0}} LR0 ;;
    DEC LR2 1 ; SET LR3 CR0 ;;
plane:
{% if in0_d3 // 4 > 0 %}
{% if in0_d3 // 4 <= 32 and in0_d2 * 4 <= 128 %}
{% for i in range(in0_d3 // 4) %}
    {{copy(cr.tail)}}
{% endfor %}
{% else %}
    SET LR4 CR0 ;;
group:
    {{repeat(in0_d2 * 4 // 128, cr.fullchunks, cr.full, 'fullrows')}}
{% if in0_d2 * 4 % 128 %}
    {{copy(cr.tail)}}
{% endif %}
    INC LR4 1 ; BLT.S LR4 {{cr.groups}} group ;;
{% endif %}
{% endif %}
{% if in0_d3 % 4 %}
    {{repeat(in0_d2 * (in0_d3 % 4) // 128, cr.partchunks, cr.full, 'partrows')}}
{% if in0_d2 * (in0_d3 % 4) % 128 %}
    {{copy(cr.partial)}}
{% endif %}
    {{repeat((in0_d2 * 4 + 127) // 128 - (in0_d2 * (in0_d3 % 4) + 127) // 128, cr.zerochunks, cr.zero, 'zerorows')}}
{% endif %}
    INC LR3 1 ; BLT.S LR3 {{cr.planes}} plane ;;
    HALT ;;
