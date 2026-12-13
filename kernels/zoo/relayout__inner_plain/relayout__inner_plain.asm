{# Each packed row group contains four consecutive channel vectors. #}
{% macro channel(c, live, label) %}
    SET LR9 LR4 ; SET LR6 CR0 ; SET LR7 CR0 ;;
{% if live %}
    LD.MULT R0 LR9 {{cr.in0}} ;;
{% endif %}
{{label}}_{{c}}:
{% if live %}
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR5 1 ;;
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR5 1 ;;
{% endif %}
    BLT.S LR5 {{cr.lastlane}} {{label}}_nostore_{{c}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
{{label}}_nostore_{{c}}:
{% if live %}
    BLT.S LR6 {{cr.lastlane}} {{label}}_nocarry_{{c}} ;;
    SET LR6 CR0 ; INC LR9 1 ; LD.MULT R0 LR9 {{cr.in0}} ;;
    DEC LR6 1 ;;
{{label}}_nocarry_{{c}}:
    INC LR6 1 ;;
{% endif %}
    INC LR7 1 ; BLT.S LR7 {{cr.width}} {{label}}_{{c}} ;;
    ADD LR4 LR4 {{cr.stride}} ;;
{% endmacro %}
{% macro group(n, label) %}
    SET LR4 LR3 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
{% for c in range(4) %}
    {{channel(c, c < n, label)}}
{% endfor %}
{% if (4 * in0_d3) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
{% endmacro %}
{% macro fastgroup() %}
    SET LR4 LR3 ;;
{% for c in range(4) %}
    SET LR6 {{cr.byteslo}} ; SET LR7 {{cr.byteslo}} ; SET LR8 {{cr.byteslo}} ;;
    SET LR9 {{cr.byteslo}} ; ADDBI LRD6 4 ;;
    ADDBI LRD8 4 ;;
    SET LR6 {{cr.byteslo}} ; SET LR8 {{cr.byteslo}} ; LD.MULT.CYCLIC LR4 {{cr.in0}} LR0 ;;
{% if (c * in0_d3) % 128 %}
    ADDBI LRD8 {{(c * in0_d3) % 128}} ;;
{% endif %}
{% for i in range(in0_d3 // 8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD6 LRD8 0 {% if not loop.first %}; ADDBI LRD6 8 ; ADDBI LRD8 8{% endif %} ;;
{% endfor %}
{% if ((c + 1) * in0_d3) % 128 == 0 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; ADD LR4 LR4 {{cr.stride}} ;;
{% else %}
    ADD LR4 LR4 {{cr.stride}} ;;
{% endif %}
{% endfor %}
{% if (4 * in0_d3) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR10 CR0 ;;
batch:
    SET LR11 LR1 ; SET LR12 CR0 ;;
height:
    SET LR3 LR11 ; SET LR13 CR0 ;;
{% if in0_d1 // 4 %}
groups:
{% if in0_d1 % 4 == 0 and in0_d3 <= 128 and in0_d3 % 8 == 0 and 128 % in0_d3 == 0 %}
    {{fastgroup()}}
{% else %}
    {{group(4, 'full')}}
{% endif %}
    SET LR3 LR4 ; INC LR13 1 ; BLT.S LR13 {{cr.groups}} groups ;;
{% endif %}
{% if in0_d1 % 4 %}
    {{group(in0_d1 % 4, 'tail')}}
{% endif %}
    ADD LR11 LR11 LR15 ; INC LR12 1 ; BLT.S LR12 LR14 height ;;
    ADD LR1 LR1 {{cr.batchstride}} ; INC LR10 1 ; BLT.S LR10 {{cr.batches}} batch ;;
    HALT ;;
