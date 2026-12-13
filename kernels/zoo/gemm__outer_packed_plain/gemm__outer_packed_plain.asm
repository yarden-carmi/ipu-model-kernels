{# Each output row contains up to four columns of one channel plane. #}
{% macro rows(label, count, ds) %}
{% if count %}
    SET LR8 CR0 ; SET LR9 CR0 ;;
{% for i in range(0, count - 1, 255) %}
    INC LR9 {{[255, count - 1 - i]|min}} ;;
{% endfor %}
{{label}}:
    SET LR1 LR6 ; SET LR2 LR14 ; SET LR3 CR0 ;;
    DEC LR2 1 ;;
    LD.MULT R0 LR2 {{cr.w}} ; INC LR2 1 ;;
    MULT.EE LR3 CR1 0 LR3 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{cr.w}} ; INC LR2 1 ;;
    MULT.EE LR3 CR1 0 LR3 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT R0 LR2 {{cr.w}} ; INC LR2 1 ;;
    MULT.EE LR3 CR1 0 LR3 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; SET LR4 {{cr.kcount}} ;;
{{label}}_k:
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR3 ;;
    LD.MULT R0 LR2 {{cr.w}} ; INC LR2 1 ;;
    MULT.RC.VE LR3 LR3 0 LR3 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT R0 LR2 {{cr.w}} ; INC LR2 1 ;;
    MULT.RC.VE LR3 LR3 0 LR3 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT R0 LR2 {{cr.w}} ; INC LR2 1 ;;
    MULT.RC.VE LR3 LR3 0 LR3 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; ADD LR1 LR1 {{cr.channel_step}} ; DEC LR4 1 ; BNE LR4 CR1 {{label}}_k ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ; INC LR6 1 ; INC LR8 1{% if count > 1 %} ; BLT.S LR8 LR9 {{label}}{% endif %} ;;
{% endif %}
{% endmacro %}
{% macro group(label, cols) %}
    {{ rows(label ~ '_full', (cols * in0_d2) // 128, cr.full ~ '.L') }}
    {{ rows(label ~ '_tail', 1 if (cols * in0_d2) % 128 else 0, cr.tails ~ ('.L' if cols == 4 else '.H')) }}
{% for i in range(((4 * in0_d2 + 127) // 128) - ((cols * in0_d2 + 127) // 128)) %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ; INC LR6 1 ;;
{% endfor %}
{% endmacro %}
    SET LR5 CR0 ; SET LR7 CR0 ; SET LR12 {{cr.batches}} ;;
    DEC LR5 1 ;;
batch:
    SET LR13 {{cr.channels}} ; SET LR14 CR0 ;;
channel:
    SET LR6 LR7 ; SET LR10 CR0 ;;
{% if in0_d3 // 4 %}
    SET LR11 CR0 ;;
{% for i in range(0, in0_d3 // 4, 255) %}
    INC LR11 {{[255, in0_d3 // 4 - i]|min}} ;;
{% endfor %}
group_loop:
    {{group('normal', 4)}}
    DEC LR11 1 ; BNE LR11 CR1 group_loop ;;
{% endif %}
{% if in0_d3 % 4 %}
    {{group('last', in0_d3 % 4)}}
{% endif %}
    ADD LR14 LR14 {{cr.coeff_stride}} ; DEC LR13 1 ; BNE LR13 CR1 channel ;;
    ADD LR7 LR7 {{cr.batch_stride}} ; DEC LR12 1 ; BNE LR12 CR1 batch ;;
    HALT ;;
