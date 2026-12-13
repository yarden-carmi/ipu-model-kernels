{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set h = in0_d2 %}
{% set group_rows = (4*h+127)//128 %}
{% set ocrows = (out0_d1+127)//128 %}
{% macro step(reg, n) %}
{% for i in range(0, n|abs, 255) %}
 {{ 'INC' if n > 0 else 'DEC' }} {{reg}} {{[255,n|abs-i]|min}} ;;
{% endfor %}
{% endmacro %}
{# Advance a normalized row/lane pair by a compile-time step. #}
{% macro move(row, lane, n, tag) %}
 {{step(row,n//128)}}
 {% if n%128 %}
 INC {{lane}} {{n%128}} ;;
 BLT.S {{lane}} {{cr.counts}}.H {{tag}} ;;
 DEC {{lane}} 128 ; INC {{row}} 1 ;;
 {{tag}}:
 {% endif %}
{% endmacro %}
{% macro column(row, lane, coord, n, tag) %}
{# Advance whole groups, then deal with a possible crossing of the last slot. #}
{% if n%4 %}
 SET LR13 CR0 ;;
 INC.MODP2 LR13 {{coord}} 2 ;;
 INC {{coord}} {{n}} ;;
 {% if n%4 > 1 %}INC LR13 {{n%4-1}} ;;{% endif %}
 BLT.S LR13 {{cr.geometry}}.L {{tag}}_normal ;;
 {{move(row,lane,(n//4)*group_rows*128+(n%4)*h+group_rows*128-4*h,tag~'_cross')}}
 B {{tag}}_end ;;
 {{tag}}_normal:
 {{move(row,lane,(n//4)*group_rows*128+(n%4)*h,tag~'_nowrap')}}
 NOP ;;
 {{tag}}_end:
{% else %}
 INC {{coord}} {{n}} ;;
 {{step(row,(n//4)*group_rows)}}
{% endif %}
{% endmacro %}
{% macro dot(first=false, bias=false) %}
 {% if bias %}MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}}{% else %}MULT.RC.VE LR0 LR12 0 LR0 {{full}} {{qi}}{% endif %} ; ACC.ADD{% if first %}.FIRST{% endif %}
{% endmacro %}
{% macro coeff() %}LD.MULT.CYCLIC LR10 {{cr.weights}} LR0{% endmacro %}
{% macro channel_digits() %}
 {{coeff()}} ; INC LR10 1 ;;
 {% for d in range(3) %}
 {{dot()}} ; {{coeff()}} ; INC LR10 1 ;;
 {% endfor %}
{% endmacro %}

 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 DEC LR2 1 ;;
channel_loop:
 SET LR3 LR1 ; SET LR4 CR0 ; SET LR5 CR0 ;;
 SET LR6 CR0 ;;
 {{step('LR4',-padding)}}
 {{step('LR5',(-padding)//128)}}
 {{step('LR6',(-padding)%128)}}
y_loop:
 SET LR7 LR4 ; SET LR8 {{cr.origin}}.L ; SET LR9 {{cr.origin}}.H ;;
 SET LR7 CR0 ;;
 {% if padding %}DEC LR7 {{padding}} ;;{% endif %}
x_loop:
 SET LR10 LR2 ; SET LR15 LR7 ;;
 {{coeff()}} ; INC LR10 1 ;;
 {% for d in range(4) %}
 {{dot(d==0,true)}} {% if not loop.last %}; {{coeff()}} ; INC LR10 1{% endif %} ;;
 {% endfor %}
 ADD LR11 LR8 LR5 ; ADD LR12 LR9 LR6 ;;
 BLT.S LR12 {{cr.counts}}.H kx_loop ;;
 DEC LR12 128 ; INC LR11 1 ;;
kx_loop:
 SET LR14 LR4 ;;
ky_loop:
 BLT.S LR15 CR0 skip_tap ;;
 BGE.S LR15 {{cr.input_hw}}.H skip_tap ;;
 BLT.S LR14 CR0 skip_tap ;;
 BGE.S LR14 {{cr.input_hw}}.L skip_tap ;;
 {% if cin <= 32 %}
 LD.MULT R0 LR11 {{cr.in0}} ;;
 {% for c in range(cin) %}
 {{channel_digits()}}
 {{dot()}} {% if not loop.last %}; ADD LR11 LR11 {{cr.channel_stride}} ; LD.MULT R0 LR11 {{cr.in0}}{% else %}; ADD LR11 LR11 {{cr.channel_stride}}{% endif %} ;;
 {% endfor %}
 {% else %}
 SET LR13 CR0 ;;
dot_loop:
 LD.MULT R0 LR11 {{cr.in0}} ;;
 {{channel_digits()}}
 {{dot()}} ; ADD LR11 LR11 {{cr.channel_stride}} ; INC LR13 1 ; BLT.S LR13 {{cr.counts}}.L dot_loop ;;
 {% endif %}
 SUB LR11 LR11 {{cr.channel_reset}} ; B next_tap ;;
skip_tap:
 ADD LR10 LR10 {{cr.tap_skip}} ;;
next_tap:
 {{move('LR11','LR12',1,'tap_y_ready')}}
 INC LR14 1 ; SET LR13 LR4 ;;
 INC LR13 {{kh}} ;;
 BLT.S LR14 LR13 ky_loop ;;
 SET LR13 LR7 ;;
 INC LR13 {{kw-1}} ;;
 BGE.S LR15 LR13 pixel_done ;;
 {{move('LR11','LR12',-kh,'tap_y_reset')}}
 {{column('LR11','LR12','LR15',1,'tap_x')}}
 B kx_loop ;;
pixel_done:
 {% if out0_d1%128 and ocrows>1 %}
 BGE.S LR1 {{cr.geometry}}.H store_tail ;;
 {% endif %}
 {% if not out0_d1%128 or ocrows>1 %}
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR3 {% if out0_d1%128 %}; B stored{% endif %} ;;
 {% endif %}
 {% if out0_d1%128 %}
 {% if ocrows>1 %}store_tail:{% endif %}
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
 {% endif %}
stored:
 INC LR3 {{ocrows}} ;;
 {{column('LR8','LR9','LR7',stride,'output_x')}}
 BLT.S LR7 {{cr.ends}}.H x_loop ;;
 {{move('LR5','LR6',stride,'output_y')}}
 INC LR4 {{stride}} ;;
 BLT.S LR4 {{cr.ends}}.L y_loop ;;
 SET LR2 LR10 ; BLT.S LR1 {{cr.geometry}}.H channel_loop ; INC LR1 1 ;;
 HALT ;;
