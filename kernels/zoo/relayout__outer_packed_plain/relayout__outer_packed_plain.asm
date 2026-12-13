{% macro row(mask) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{mask}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ;;
{% endmacro %}
{% macro repeat(n, bound, mask, tag) %}
{% if n > 0 %}
    SET LR5 CR0 ;;
loop_{{tag}}:
    {{row(mask)}}
    INC LR5 1 ; BLT.S LR5 {{bound}} loop_{{tag}} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR3 CR0 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
outer:
{% if in0_d2 // 4 %}
    SET LR4 CR0 ;;
group:
{% if in0_d1 * 4 <= 128 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.fulltail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 {{cr.height_groups}} group ;;
{% else %}
    {{repeat(in0_d1 * 4 // 128, cr.full_chunks, cr.full, 'full')}}
{% if (in0_d1 * 4) % 128 %}
    {{row(cr.fulltail)}}
{% endif %}
    INC LR4 1 ; BLT.S LR4 {{cr.height_groups}} group ;;
{% endif %}
{% endif %}
{% if in0_d2 % 4 %}
    {{repeat((in0_d2 % 4) * in0_d1 // 128, cr.last_chunks, cr.full, 'last')}}
{% if ((in0_d2 % 4) * in0_d1) % 128 %}
    {{row(cr.lasttail_ds)}}
{% endif %}
    {{repeat((in0_d1 * 4 + 127) // 128 - ((in0_d2 % 4) * in0_d1 + 127) // 128, cr.zero_chunks, cr.zero, 'zero')}}
{% endif %}
    INC LR3 1 ; BLT.S LR3 {{cr.outer}} outer ;;
    HALT ;;
