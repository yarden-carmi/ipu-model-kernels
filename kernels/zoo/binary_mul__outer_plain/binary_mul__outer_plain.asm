{% macro affine(ds, next, branch) %}
 MULT.RC.VV LR0 R0 0 LR4 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
 MULT.RC.VV LR1 R0 0 LR4 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ;;
 MULT.RC.VE LR2 CR1 0 LR4 {{cr.full}}.L {{cr.qf_c1}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR11 ; INC LR11 1 ; {{next}} ; {{branch}} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR4 CR0 ; SET LR6 CR0 ; SET LR10 CR0 ;;
 SET LR11 CR0 ;; DEC LR11 1 ;;
 INC LR1 128 ; INC LR2 128 ;;
 INC LR2 128 ;;
channel:
 LD.MULT.CYCLIC LR6 {{cr.c0}} LR0 ; SET LR12 CR0 ;;
 LD.MULT.CYCLIC LR6 {{cr.c2}} LR1 ;;
 LD.MULT.CYCLIC LR6 {{cr.c1}} LR2 ;;
 LD.MULT R0 LR10 {{cr.in0}} ;;
row:
 {% for b in range((in0_d2 + 127) // 128) %}
 {{affine(cr.active ~ '.L' if loop.last else cr.full ~ '.L', 'INC LR10 1 ; LD.MULT R0 LR10 ' ~ cr.in0, 'INC LR12 1 ; BLT.S LR12 ' ~ cr.rows_per_channel ~ ' row' if loop.last else '')}}
 {% endfor %}
 INC LR6 1 ; BLT.S LR6 {{cr.channels_total}} channel ;;
 HALT ;;
