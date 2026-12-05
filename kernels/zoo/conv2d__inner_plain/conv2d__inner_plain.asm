{% set qi = cr.qf_in0 ~ '.L' %}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
SET LR5 CR0 ;;
DEC LR5 1 ;;
row:
SET LR3 CR0 ; SET LR12 CR0 ;;
pixel:
SET LR4 CR0 ; SET LR6 CR0 ;;
DEC LR6 1 ;;
block:
LD.MULT.CYCLIC LR6 {{cr.weights}} LR0 ; INC LR6 1 ;;
MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{qi}} ; ACC.ADD.FIRST ; SET LR7 CR0 ;;
LD.MULT.CYCLIC LR6 {{cr.weights}} LR0 ; INC LR6 1 ;;
MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{qi}} ; ACC.ADD ;;
channel:
{% if kh == 1 and kw == 1 and padding == 0 %}
ADD LR8 LR1 LR7 ;;
LD.MULT R0 LR8 {{cr.in0}} ;;
LD.MULT.CYCLIC LR6 {{cr.weights}} LR0 ; INC LR6 1 ;;
MULT.RC.VE LR0 LR12 0 LR0 {{cr.full}}.L {{qi}} ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{cr.weights}} LR0 ; INC LR6 1 ;;
MULT.RC.VE LR0 LR12 0 LR0 {{cr.full}}.L {{qi}} ; ACC.ADD ; INC LR7 1 ;;
{% else %}
{% for ky in range(kh) %}
SET LR11 LR2 ; SET LR8 LR1 ;;
{% if stride == 2 %}ADD LR11 LR11 LR2 ;;{% endif %}
{% if ky-padding > 0 %}INC LR11 {{ky-padding}} ; ADD LR8 LR8 {{cr.cin}} ;;
{% elif ky-padding < 0 %}DEC LR11 {{padding-ky}} ; SUB LR8 LR8 {{cr.cin}} ;;{% endif %}
BLT.S LR11 CR0 skip_y_{{ky}} ;;
BGE.S LR11 {{cr.height}} skip_y_{{ky}} ;;
ADD LR8 LR8 LR7 ;;
LD.MULT R0 LR8 {{cr.in0}} ;;
{% for kx in range(kw) %}
SET LR9 LR12 ;;
{% if kx-padding > 0 %}INC LR9 {{kx-padding}} ;;
{% elif kx-padding < 0 %}DEC LR9 {{padding-kx}} ;;{% endif %}
BLT.S LR9 CR0 skip_x_{{ky}}_{{kx}} ;;
BGE.S LR9 {{cr.width}} skip_x_{{ky}}_{{kx}} ;;
LD.MULT.CYCLIC LR6 {{cr.weights}} LR0 ; INC LR6 1 ;;
MULT.RC.VE LR0 LR9 0 LR0 {{cr.full}}.L {{qi}} ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{cr.weights}} LR0 ; INC LR6 1 ;;
MULT.RC.VE LR0 LR9 0 LR0 {{cr.full}}.L {{qi}} ; ACC.ADD ; B done_x_{{ky}}_{{kx}} ;;
skip_x_{{ky}}_{{kx}}:
INC LR6 2 ;;
done_x_{{ky}}_{{kx}}:
{% endfor %}
B done_y_{{ky}} ;;
skip_y_{{ky}}:
INC LR6 {{kw * 2}} ;;
done_y_{{ky}}:
{% endfor %}
INC LR7 1 ;;
{% endif %}
BLT.S LR7 {{cr.cin}} channel ;;
{% if out0_d1 % 128 %}
INC LR4 1 ;;
BGE.S LR4 {{cr.blocks}} last_block ;;
ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ; B block ;;
last_block:
ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ;;
{% else %}
ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ; INC LR4 1 ;;
BLT.S LR4 {{cr.blocks}} block ;;
{% endif %}
INC LR3 1 ; INC LR12 {{stride}} ;;
BLT.S LR3 {{cr.outwidth}} pixel ;;
INC LR2 1 ; ADD LR1 LR1 {{cr.rowstep}} ;;
BLT.S LR2 {{cr.outheight}} row ;;
HALT ;;
