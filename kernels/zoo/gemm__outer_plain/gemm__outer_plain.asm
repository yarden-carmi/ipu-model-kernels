{% macro group(cols, label, tail) %}
{% for col in range(cols) %}
    SET LR1 LR6 ; SET LR8 CR0 ;; 
    DEC LR1 1 ;;
{{label}}_column_{{col}}:
    SET LR2 LR14 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; INC LR1 1 ;;
    LD.MULT R0 LR2 {{cr.w}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.full}}.L ; LD.MULT R0 LR2 {{cr.w}} ; INC LR2 1 ;;
{% for chunk in range((k + 127) // 128) %}
{% for digit in range(3) %}
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR4 {{cr.full}}.L{% if digit < 2 %} ; LD.MULT R0 LR2 {{cr.w}} ; INC LR2 1{% elif chunk + 1 < (k + 127) // 128 %} ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; INC LR1 1{% endif %} ;;
{% if digit == 2 and chunk + 1 < (k + 127) // 128 %}
    LD.MULT R0 LR2 {{cr.w}} ; INC LR2 1 ;;
{% endif %}
{% endfor %}
{% endfor %}
    INC LR4 1 ; INC LR8 1 ; ADD LR1 LR1 {{cr.row_step}} ;;
    SUB LR1 LR1 {{cr.pitch_step}} ;;
    BLT.S LR4 LR10 {{label}}_nostore_{{col}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ; SET LR4 CR0 ;;
{{label}}_nostore_{{col}}:
    BLT.S LR8 {{cr.spatial}} {{label}}_column_{{col}} ;;
    ADD LR6 LR6 {{cr.pitch_step}} ;;
{% endfor %}
{% if (cols * out0_d2) % 128 != 0 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tails}}.{{tail}} {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ; SET LR4 CR0 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR7 CR0 ;;
    SET LR10 CR0 ; DEC LR5 1 ;;
    INC LR10 128 ;;
    SET LR12 {{cr.batches}} ;;
batch:
    SET LR13 {{cr.channels}} ; SET LR14 CR0 ;;
channel:
    SET LR6 LR7 ; SET LR4 CR0 ; SET LR9 CR0 ;;
{% for i in range(0, out0_d3 // 4, 255) %}
    INC LR9 {{[255, out0_d3 // 4 - i]|min}} ;;
{% endfor %}
{% if out0_d3 // 4 %}
group_loop:
    {{group(4, 'group', 'L')}}
    DEC LR9 1 ; BNE LR9 CR1 group_loop ;;
{% endif %}
{% if out0_d3 % 4 %}
    {{group(out0_d3 % 4, 'last', 'H')}}
{% endif %}
    ADD LR14 LR14 {{cr.coeff_stride}} ; DEC LR13 1 ; BNE LR13 CR1 channel ;;
    ADD LR7 LR7 {{cr.batch_stride}} ; DEC LR12 1 ; BNE LR12 CR1 batch ;;
    HALT ;;
