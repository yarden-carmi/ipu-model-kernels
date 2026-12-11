{% set full = cr.store_ds ~ '.L' %}
{% set tail = cr.store_ds ~ '.H' %}
{% macro mac(scalar, first=false, step='', branch='') %}
 MULT.RC.VE LR0 {{scalar}} 0 LR0 {{full}} {{cr.qf_in0}}.L ; ACC.ADD{% if first %}.FIRST{% endif %} ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1{{step}}{{branch}} ;;
{% endmacro %}
{% macro dot(label, first) %}
 SET LR2 LR6 ; SET LR9 {{cr.blocks}} ;;
 DEC LR2 1 ; DEC LR4 1 ;;
 LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
 {{mac('CR1',first)}}
{{label}}_block:
 SET LR3 LR11 ; LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ; DEC LR9 1 ; BEQ LR9 CR1 {{label}}_tail ;;
{{label}}_lane:
 {{mac('LR3',false,' ; INC LR3 1',' ; BLT.S LR3 ' ~ cr.zero_ds ~ '.L ' ~ label ~ '_lane')}}
 B {{label}}_block ;;
{{label}}_tail:
{% if (k-1)%128 %}
 {{mac('LR3',false,' ; INC LR3 1',' ; BLT.S LR3 LR15 ' ~ label ~ '_tail')}}
{% else %}
 {{mac('CR0',false,' ; INC LR3 1')}}
{% endif %}
{% endmacro %}
{% macro advance(label) %}
 ADD LR7 LR7 {{cr.wstep}} ;;
 BLT.S LR7 {{cr.wlimit}} {{label}} ;;
 SET LR7 CR0 ; ADD LR6 LR6 {{cr.pitch}} ;;
{{label}}:
{% endmacro %}
{% macro store(ds) %}
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
 INC LR5 1 ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
 SET LR7 CR0 ; SET LR12 {{cr.planes}} ; SET LR14 CR0 ;;
 SET LR11 CR0 ;;
 DEC LR11 1 ;;
plane:
 SET LR8 {{cr.rows}} ;;
group:
 SET LR10 CR0 ;;
 INC LR10 {{9 if out0_d3 == 64 else 1}} ;;
{% if out0_d3 == 64 %}
 BLT.S LR10 LR8 pair ;;
 SET LR10 LR8 ;;
pair:
 SET LR4 LR7 ;;
 {{dot('low',true)}}
 {{advance('first_advanced')}}
 DEC LR10 1 ; DEC LR8 1 ; BEQ LR10 CR1 single ;;
 BNE LR7 CR0 second_ready ;;
 SET LR4 {{cr.wlimit}} ;;
 {{dot('high',false)}}
second_ready:
 {{store(full)}}
 {{advance('second_advanced')}}
 DEC LR10 1 ; DEC LR8 1 ;;
 BNE LR10 CR0 pair ;;
 B group_end ;;
single:
 {{store(tail)}}
group_end:
 {# Every group occupies eight physical rows, including zero padding. #}
 {# Align using a group end pointer instead of rounding the address. #}
 ADD LR14 LR14 {{cr.group_rows}} ;;
 BEQ LR5 LR14 group_done ;;
padding:
 {{store(cr.zero_ds ~ '.H')}}
 BNE LR5 LR14 padding ;;
group_done:
 BNE LR8 CR0 group ;;
{% else %}
 SET LR13 {{cr.group_rows}} ;;
tile:
 SET LR4 LR7 ;;
 {{dot('tile',true)}}
 DEC LR13 1 ; BEQ LR13 CR1 tail_store ;;
 {{store(full)}}
 {{advance('tile_advanced')}}
 B tile ;;
tail_store:
 {{store(tail)}}
 {{advance('row_advanced')}}
 DEC LR8 1 ; BNE LR8 CR1 group ;;
{% endif %}
 DEC LR12 1 ; BNE LR12 CR1 plane ;;
 HALT ;;
