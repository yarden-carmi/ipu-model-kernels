{# Pack adjacent feature planes, preserving the lane axis. #}
{% macro feature(tag) %}
    SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR3 {{cr.in0}} ;;
{{tag}}:
    MULT.EE LR1 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.full_ds}}.H ; INC LR4 1 ; INC LR2 1 ;;
    INC LR1 1 ; BNE LR1 LR10 {{tag}}_no_input_wrap ;;
    SET LR1 CR0 ; INC LR3 1 ; LD.MULT R0 LR3 {{cr.in0}} ;;
{{tag}}_no_input_wrap:
    BNE LR4 LR10 {{tag}}_no_output_wrap ;;
    SUB LR4 LR0 CR1 ; INC LR5 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
{{tag}}_no_output_wrap:
    BLT.S LR2 {{cr.feature_bound}} {{tag}} ;;
    ADD LR6 LR6 {{cr.feature_rows}} ;;
    SET LR3 LR6 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; DEC LR5 1 ;;
    SET LR10 CR0 ;;
    INC LR10 127 ;;
batch:
{% if in0_d2 >= 2 %}
    SET LR8 CR0 ;;
pair:
{% if in0_d1 <= 2048 %}
{% for row in range((2 * in0_d1 + 127) // 128) %}
    SUB LR4 LR0 CR1 ;;
    {% set s = namespace(pos=row*128) %}
    {% for part in range(3) %}
      {% set end = [row*128+128, 2*in0_d1] | min %}
      {% if s.pos < end %}
        {% set feature_index = s.pos // in0_d1 %}
        {% set feature_pos = s.pos % in0_d1 %}
        {% set count = [end-s.pos, in0_d1-feature_pos, 128-(feature_pos % 128)] | min %}
        {% set offset = feature_index * ((in0_d1+127)//128) + feature_pos//128 %}
    SET LR3 LR6 ; SUB LR1 LR0 CR1 ; SET LR2 CR0 ;;
    SET LR11 CR0{% if offset %} ; INC LR3 {{offset}}{% endif %}{% if feature_pos % 128 %} ; INC LR1 {{feature_pos % 128}}{% endif %} ;;
    {% if count > 1 %}INC LR11 {{count - 1}} ;;{% endif %}
    LD.MULT R0 LR3 {{cr.in0}} ;;
pack_{{row}}_{{part}}:
    MULT.EE LR1 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.full_ds}}.H ; INC LR1 1 ; INC LR4 1 ; INC LR2 1 ; BLT.S LR2 LR11 pack_{{row}}_{{part}} ;;
        {% set s.pos = s.pos + count %}
      {% endif %}
    {% endfor %}
    INC LR5 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {% if row == (2*in0_d1-1)//128 and (2*in0_d1)%128 %}{{cr.tail_ds}}.L{% else %}{{cr.full_ds}}.L{% endif %} {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
{% endfor %}
    ADD LR6 LR6 {{cr.feature_rows}} ;;
    ADD LR6 LR6 {{cr.feature_rows}} ;;
{% else %}
    SET LR3 LR6 ; SUB LR4 LR0 CR1 ;;
    {{feature('first_feature')}}
    {{feature('second_feature')}}
{% if (2 * in0_d1) % 128 %}
    INC LR5 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
{% endif %}
{% endif %}
    INC LR8 1 ; BLT.S LR8 {{cr.pair_bound}} pair ;;
{% endif %}
{% if in0_d2 % 2 %}
    SET LR3 LR6 ; SUB LR4 LR0 CR1 ;;
    {{feature('odd_feature')}}
{% if in0_d1 % 128 %}
    INC LR5 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.odd_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
{% endif %}
{% endif %}
    INC LR7 1 ; BLT.S LR7 {{cr.batch_bound}} batch ;;
    HALT ;;
