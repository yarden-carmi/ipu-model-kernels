{% set ic = (cin+127)//128 %}
{% set ds = cr.ds128 ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qw = cr.qf_weights ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% macro step(r,n) %}
{% for k in range(0,n,255) %} INC {{r}} {{ [255,n-k]|min }} ;; {% endfor %}
{% endmacro %}
{% macro zeros(label,count) %}
{% if count %}
 SET LR14 CR0 ; SET LR15 CR0 ;;
 {{ step('LR15',count-1) }}
{{label}}:
 MULT.VE LR0 CR0 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.pad}} LR9 ; INC LR9 1 ; INC LR14 1 ; BLT.S LR14 LR15 {{label}} ;;
{% endif %}
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR9 CR0 ;;
 DEC LR9 1 ; DEC LR1 1 ;;
{% for i in range(5) %} LD.LUT {{i}} {{cr.lut}} LR1 ; INC LR1 1 ;; {% endfor %}
 {{ zeros('left_pad',padding*ic) }}
 SET LR12 CR0 ; SET LR14 CR0 ; SET LR15 {{cr.copy_last}} ;;
copy_input:
 LD.MULT R0 LR12 {{cr.in0}} ;;
 MULT.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.pad}} LR9 ; INC LR9 1 ; INC LR12 1 ; INC LR14 1 ; BLT.S LR14 LR15 copy_input ;;
 {{ zeros('right_pad',padding*ic) }}
 SET LR2 CR0 ; SET LR3 CR0 ; SET LR8 CR0 ;;
channel_loop:
 SET LR5 CR0 ; SET LR7 CR0 ;;
{% macro block(label,count,store_ds,loop_blocks) %}
{{label}}:
 SET LR13 LR3 ; SET LR14 CR0 ; SET LR11 CR0 ;;
 LD.MULT.CYCLIC LR13 {{cr.weights}} LR0 ;;
 INC LR13 1 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qw}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR13 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qw}} ; ACC.ADD ;;
 {{step('LR11',count-1)}}
{{label}}_pixel:
 SET LR4 LR5 ; SET LR13 LR3 ;;
 INC LR13 2 ;;
{% for t in range(kw*ic) %}
 LD.MULT R0 LR4 {{cr.pad}} ;;
 LD.MULT.CYCLIC LR13 {{cr.weights}} LR0 ; INC LR4 1 ;;
 INC LR13 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{qi}} ; AGG.SUM LR14 {{ds}} ; LD.MULT.CYCLIC LR13 {{cr.weights}} LR0 ;;
 INC LR13 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{qi}} ; AGG.SUM LR14 {{ds}} ;;
{% endfor %}
 INC LR5 {{stride*ic}} ; INC LR14 1 ; BLT.S LR14 LR11 {{label}}_pixel ;;
 ACTIVATE.QUANTIZE generic {{store_ds}} {{qo}} {{cr.out0}} LR8 ;;
 INC LR8 1 ; INC LR7 1 ;;
{% if loop_blocks %}
 BLT.S LR7 {{cr.full_blocks}} {{label}} ;;
{% endif %}
{% endmacro %}
{% if out0_d2//128 %}{{block('full_block',128,ds,true)}}{% endif %}
{% if out0_d2%128 %}{{block('last_block',out0_d2%128,cr.ds_last ~ '.L',false)}}{% endif %}
 INC LR2 1 ; ADD LR3 LR3 {{cr.weight_block}} ;;
 BLT.S LR2 {{cr.channels}} channel_loop ;;
 HALT ;;
