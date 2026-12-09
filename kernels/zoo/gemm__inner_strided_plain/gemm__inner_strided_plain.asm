 SET LR0 CR0 ; SET LR13 CR0 ;;
 DEC LR13 1 ;;
{% for b in range(in0_d0) %}
{% for g in range((in0_d1 + 127) // 128) %}
 SET LR6 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
 INC LR6 {{ (g * 128 // in0_d2) * in0_d0 * ((in0_d2 + 127) // 128) + b * ((in0_d2 + 127) // 128) + (g * 128 % in0_d2) // 128 }} ; INC LR8 {{ [128, in0_d1 - g * 128] | min }} ;;
pixel_{{b}}_{{g}}:
 SET LR7 CR0 ; SET LR10 CR0 ;;
chunk_{{b}}_{{g}}:
 LD.MULT R0 LR7 {{ cr.w }} ; SET LR5 LR6 ;;
 MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ; INC LR7 1 ; SET LR4 CR0 ;;
 LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if k > 1 %}
k_{{b}}_{{g}}:
 MULT.RC.VE LR0 LR9 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR5 LR5 {{ cr.step }} ; INC LR7 1 ; INC LR4 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
 LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ; BLT.S LR4 {{ cr.km1 }} k_{{b}}_{{g}} ;;
{% endif %}
 MULT.RC.VE LR0 LR9 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if n % 128 %}{{ cr.tail }}.L{% else %}{{ cr.full }}.L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ;;
{% if n > 128 %}
 INC LR10 1 ; BLT.S LR10 {{ cr.chunkm1 }} chunk_{{b}}_{{g}} ;;
{% endif %}
 INC LR9 1 ; DEC LR8 1 ; BNE LR8 CR1 pixel_{{b}}_{{g}} ;;
{% endfor %}
{% endfor %}
 HALT ;;
