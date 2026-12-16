{% macro number(reg, value) %}
 SET {{reg}} CR0 ;;
 {% for bit in range(value.bit_length() - 1, -1, -1) %}
 {% if not loop.first %}ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
 {% if (value // 2**bit) % 2 %}INC {{reg}} 1 ;;{% endif %}
 {% endfor %}
{% endmacro %}
{% macro channels(count, label, tail) %}
 SET LR8 CR0 ; LD.MULT R0 LR5 {{cr.in0}} ;;
 DEC LR8 1 ;;
 {% if count > 1 %}
 {{number('LR7', count - 2)}}
 DEC LR7 1 ;;
{{label}}:
 MULT.EE LR6 CR1 0 LR15 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; LD.MULT R0 LR5 {{cr.in0}} ; ADD LR5 LR5 {{cr.KI}} ; INC LR8 1 ; BLT.S LR8 LR7 {{label}} ;;
 {% endif %}
 MULT.EE LR6 CR1 0 LR15 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; ADD LR5 LR5 {{cr.KI}} ; INC LR8 1 ;;
 ACTIVATE.QUANTIZE identity {{cr.tail if tail else cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR4 ; INC LR4 1 ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR4 CR0 ; SET LR10 CR0 ;;
 DEC LR4 1 ; SET LR15 CR0 ;;
 {{number('LR12', in0_d0 - 1)}}
 {{number('LR14', in0_d2 - 1)}}
 {% if in0_d2 > 128 %}{{number('LR13', 128)}}{% endif %}
batch:
 SET LR1 CR0 ; SET LR6 CR0 ; SET LR9 CR0 ;;
pixel:
 ADD LR5 LR0 LR1 ;;
 {% if in0_d1 // 128 %}
 {% if in0_d1 // 128 <= 32 %}
 {% for g in range(in0_d1 // 128) %}
 {{channels(128, 'channel_full_' ~ g, false)}}
 {% endfor %}
 {% else %}
 SET LR11 CR0 ;;
group:
 {{channels(128, 'channel_full', false)}}
 {{number('LR7', in0_d1 // 128 - 1)}}
 INC LR11 1 ; BLT.S LR11 LR7 group ;;
 {% endif %}
 {% endif %}
 {% if in0_d1 % 128 %}
 {{channels(in0_d1 % 128, 'channel_tail', true)}}
 {% endif %}
 INC LR6 1 ;;
 {% if in0_d2 > 128 %}
 BLT.S LR6 LR13 no_wrap ;;
 SET LR6 CR0 ; INC LR1 1 ;;
no_wrap:
 {% endif %}
 INC LR9 1 ; BLT.S LR9 LR14 pixel ;;
 ADD LR0 LR0 {{cr.plane_step}} ; INC LR10 1 ; BLT.S LR10 LR12 batch ;;
 HALT ;;
