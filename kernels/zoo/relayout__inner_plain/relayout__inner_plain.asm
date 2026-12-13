{% if in0_d3 % 128 == 64 and in0_d2 % 2 == 0 %}
{% macro resh() %}
{% for i in range(8) %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD4 LRD6 0 {% if not loop.first %}; ADDBI LRD4 8 ; ADDBI LRD6 8 {% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR12 CR0 ;;
    INC LR12 128 ; SET LR13 CR0 ; DEC LR2 1 ;;
    INC LR13 64 ;;
fast_plane:
    SET LR9 CR0 ;;
fast_pair:
{% if in0_d3 // 128 %}
{% if in0_d3 // 128 <= 32 %}
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
{% for i in range(in0_d3 // 128) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ;;
{% endfor %}
{% else %}
    SET LR10 CR0 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
fast_copy:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR10 1 ; BLT.S LR10 {{cr.fullblocks}} fast_copy ;;
{% endif %}
{% endif %}
    SET LR4 {{cr.indices0}} ; SET LR5 {{cr.indices1}} ; SET LR6 {{cr.indices0}} ;;
    SET LR7 {{cr.indices1}} ; LD.MULT R0 LR1 {{cr.in0}} ;;
    INC LR1 1 ;;
    {{resh()}}
    SET LR4 {{cr.indices0}} ; SET LR5 {{cr.indices1}} ; SET LR6 {{cr.indices0}} ;;
    SET LR7 {{cr.indices1}} ; LD.MULT R0 LR1 {{cr.in0}} ;;
    ADDBI LRD6 64 ;;
    {{resh()}}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% if in0_d3 // 128 %}
{% if in0_d3 // 128 <= 32 %}
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
{% for i in range(in0_d3 // 128) %}
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR12 ; INC LR1 1 ;;
    MULT.RC.VE LR13 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endfor %}
{% else %}
    SET LR10 CR0 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
fast_shift:
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR12 ; INC LR1 1 ;;
    MULT.RC.VE LR13 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR10 1 ; BLT.S LR10 {{cr.fullblocks}} fast_shift ;;
{% endif %}
{% endif %}
    INC LR1 1 ; INC LR9 1 ; BLT.S LR9 {{cr.rows}} fast_pair ;;
    INC LR8 1 ; BLT.S LR8 {{cr.groups}} fast_plane ;;
{% elif in0_d3 % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; DEC LR2 1 ;;
copy_plane:
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
copy_row:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{cr.copyrows}} copy_row ;;
{% if in0_d2 % 2 %}
    SET LR5 CR0 ; SET LR6 CR0 ;;
    INC LR6 {{in0_d3 // 128 - 1}} ;;
copy_pad:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.one}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR5 1 ; BLT.S LR5 LR6 copy_pad ;;
{% endif %}
    SET LR3 CR0 ; INC LR4 1 ; BLT.S LR4 {{cr.groups}} copy_plane ;;
{% else %}
{% macro item(label, ds) %}
    SET LR6 CR0 ; SET LR11 CR0 ; LD.MULT R0 LR3 {{cr.in0}} ;;
    DEC LR6 1 ;;
{{label}}_element:
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR5 1 ; INC LR6 1 ; INC LR11 1 ;;
    BLT.S LR6 LR13 {{label}}_no_load ;;
    SET LR6 CR0 ; INC LR3 1 ; LD.MULT R0 LR3 {{cr.in0}} ;;
    DEC LR6 1 ;;
{{label}}_no_load:
    BLT.S LR5 LR13 {{label}}_no_store ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
{{label}}_no_store:
    BLT.S LR11 {{cr.width}} {{label}}_element ;;
{% if in0_d3 % 128 %}
    INC LR3 1 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR8 CR0 ; SET LR13 CR0 ; DEC LR2 1 ;;
    INC LR13 127 ;;
plane:
    SET LR9 CR0 ;;
{% if in0_d2 // 2 %}
group:
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
    {{item('first', cr.tail)}}
    {{item('second', cr.tail)}}
{% if (2 * in0_d3) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
    INC LR9 1 ; BLT.S LR9 {{cr.rows}} group ;;
{% endif %}
{% if in0_d2 % 2 %}
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
    {{item('odd', cr.tail)}}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
    INC LR8 1 ; BLT.S LR8 {{cr.groups}} plane ;;
{% endif %}
    HALT ;;
