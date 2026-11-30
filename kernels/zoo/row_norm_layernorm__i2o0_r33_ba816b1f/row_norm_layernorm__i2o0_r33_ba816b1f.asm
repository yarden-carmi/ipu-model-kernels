{% set q = cr.qf_gamma ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set ds = cr.ds ~ '.L' %}
{% macro scalar(op='ADD',fmt=q) %}
 MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ fmt }} ; ACC.{{ op }}
{% endmacro %}
{% macro encode(n) %}
 SET LR8 CR0 ;; INC LR8 {{ n }} ;; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR8 ;;
 LD.MULT R0 LR8 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR8 ;;
{% endmacro %}
{% macro avg(n) %}
 {{ encode(n) }}
 SET LR8 CR0 ;; INC LR8 {{ n }} ;; LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
 SET LR8 CR0 ; LD.MULT R0 LR8 {{ cr.crow }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.crow }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; SET LR8 CR0 ;; INC LR8 {{ n+1 }} ;; LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
 SET LR8 CR0 ; LD.MULT R0 LR8 {{ cr.crow }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.crow }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR6 CR0 ; SET LR3 CR0 ;;
 INC LR3 128 ; SET LR15 CR0 ;;
 INC LR15 255 ;; INC LR15 1 ;;
 {% if rows == 64 %}SET LR14 CR0 ;; INC LR14 64 ;;{% endif %}
block:
 {% if rows == 64 %}
 SET LR4 CR0 ; SET LR5 CR0 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
 {% for i in range((channels // 2 - 2) // 255) %}INC LR5 255 ;;{% endfor %}
 {% if (channels // 2 - 2) % 255 %}INC LR5 {{ (channels // 2 - 2) % 255 }} ;;{% endif %}
 MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
 MULT.RC.VE LR14 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
sum64:
 MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
 MULT.RC.VE LR14 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; BLT.S LR4 LR5 sum64 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
 MULT.RC.VE LR14 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
 {% else %}
 SET LR4 LR6 ; SET LR5 LR6 ;;
 ADD LR5 LR5 {{ cr.count }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
 SUB LR5 LR5 {{ cr.blocks }} ;;
 SUB LR5 LR5 {{ cr.blocks }} ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; ADD LR4 LR4 {{ cr.blocks }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
sum:
 MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ADD LR4 LR4 {{ cr.blocks }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; BLT.S LR4 LR5 sum ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
 {% endif %}
 {{ avg(0) }}
 {{ encode(2) }}
 {% if rows == 64 %}
 SET LR4 CR0 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
 MULT.RC.VS LR14 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
variance64:
 MULT.RC.VS LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
 MULT.RC.VS LR14 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; BLT.S LR4 LR5 variance64 ;;
 MULT.RC.VS LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
 MULT.RC.VS LR14 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
 SET LR5 {{ cr.count }} ;;
 {% else %}
 SET LR4 LR6 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; ADD LR4 LR4 {{ cr.blocks }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
variance:
 MULT.RC.VS LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ADD LR4 LR4 {{ cr.blocks }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; BLT.S LR4 LR5 variance ;;
 MULT.RC.VS LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ADD LR5 LR5 {{ cr.blocks }} ;;
 ADD LR5 LR5 {{ cr.blocks }} ;;
 {% endif %}
 {{ avg(0) }}
 SET LR8 CR0 ;; INC LR8 2 ;; LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; SET LR8 CR0 ; LD.MULT R0 LR8 {{ cr.epsilon }} ;;
 {{ scalar() }} ;;
 {{ encode(10) }}
 SET LR8 CR0 ;; INC LR8 10 ;; LD.MULT R0 LR8 {{ cr.tmp }} ;;
 {{ scalar('ADD.FIRST') }} ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
 {{ scalar() }} ; SET LR8 CR0 ;;
 INC LR8 5 ;; ACTIVATE.QUANTIZE rsqrt {{ ds }} {{ q }} {{ cr.tmp }} LR8 ;;
 LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ;;
 {{ encode(12) }}
 SET LR8 CR0 ;; INC LR8 2 ;; LD.MULT R0 LR8 {{ cr.crow }} ;;
 {{ scalar('ADD.FIRST') }} ; SET LR8 CR0 ;;
 INC LR8 12 ;; LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
 SET LR8 CR0 ;; INC LR8 10 ;; LD.MULT R0 LR8 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; SET LR8 CR0 ;;
 INC LR8 13 ;; LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
 SET LR8 CR0 ;; INC LR8 10 ;; LD.MULT R0 LR8 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ;;
 {{ encode(10) }}
 SET LR8 CR0 ;; INC LR8 5 ;; LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
 SET LR8 CR0 ;; INC LR8 10 ;; LD.MULT R0 LR8 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR8 ;;
 LD.MULT R0 LR8 {{ cr.tmp }} ; SET LR9 CR0 ;;
 INC LR9 3 ;; LD.MULT.CYCLIC LR9 {{ cr.crow }} LR3 ;;
 MULT.RC.VV LR3 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR8 ;;
 SET LR4 LR6 ; SET LR7 CR0 ; SET LR8 CR0 ;; INC LR8 11 ;; LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR15 ;;
 SET LR8 CR0 ;; INC LR8 5 ;; LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
 SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
 INC LR11 2 ; INC LR12 6 ; INC LR13 8 ;;
 {% if rows == 64 %}SET LR10 CR0 ;;{% endif %}
output:
 {% macro output_one(odd=false) %}
 SET LR9 LR7 ; LD.MULT R0 LR7 {{ cr.gamma }} ;;
 {% for i in range((channels - 1) // 255) %}INC LR9 255 ;;{% endfor %}
 MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; INC LR9 {{ (channels - 1) % 255 + 1 }} ; LD.MULT R0 LR9 {{ cr.gamma }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR7 {{ cr.gamma }} ;;
 MULT.RC.VV LR15 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ;;
 ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR12 ;;
 LD.MULT R0 LR12 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; ADD LR8 LR12 CR1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR8 ;;
 LD.MULT R0 {{ 'LR10' if rows == 64 else 'LR4' }} {{ cr.in0 }} ;;
 MULT.VE {{ 'LR14' if odd else 'LR0' }} CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ; LD.MULT R0 LR11 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; ADD LR8 LR11 CR1 ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR13 ;;
 LD.MULT R0 LR13 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; ADD LR8 LR13 CR1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR8 ;;
 LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR3 ;;
 LD.MULT R0 LR13 {{ cr.tmp }} ;;
 MULT.RC.VV LR3 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; ADD LR8 LR13 CR1 ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
 MULT.RC.VV LR3 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; ADD LR8 LR12 CR1 ; LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR3 ;;
 LD.MULT R0 LR13 {{ cr.tmp }} ;;
 MULT.RC.VV LR3 R0 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR7 {{ cr.beta }} ;;
 {{ scalar() }} ; LD.MULT R0 LR9 {{ cr.beta }} ;;
 {{ scalar() }} ; SET LR8 LR4 ; ADD LR4 LR4 {{ cr.blocks }} ; INC LR7 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.stage }} LR8 ;;
 {% endmacro %}
 {{ output_one(false) }}
 {% if rows == 64 %}
 {{ output_one(true) }}
 INC LR10 1 ; BLT.S LR4 LR5 output ;;
 {% else %}
 BLT.S LR4 LR5 output ;;
 {% endif %}
 SET LR8 CR0 ;;
 {% for i in range(((rows - 1) // 128) // 255) %}INC LR8 255 ;;{% endfor %}
 {% if ((rows - 1) // 128) % 255 %}INC LR8 {{ ((rows - 1) // 128) % 255 }} ;;{% endif %}
 INC LR6 1 ; BLT.S LR6 LR8 block ;;
 {# Convert channel-major blocks of 128 batch/token lanes to groups of 32. #}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
 SET LR9 CR0 ; SET LR11 CR0 ; SET LR13 CR0 ;;
 DEC LR13 1 ; SET LR8 CR0 ; SET LR12 CR0 ;;
 INC LR8 {{ channels // 8 - 1 }} ; SET LR10 CR0 ;;
 {% for i in range(out0_d1 // 255) %}INC LR12 255 ;;{% endfor %}
 {% if out0_d1 % 255 %}INC LR12 {{ out0_d1 % 255 }} ;;{% endif %}
 INC LR10 128 ; SET LR5 CR0 ; SET LR15 CR0 ;;
 {# Four byte indices 0,1,2,3 in the high half of a register pair. #}
 {% for bit in range(25, -1, -1) %}
 ADD LR5 LR5 LR5 ;;
 {% if (50462976 // (2 ** bit)) % 2 %}INC LR5 1 ;;{% endif %}
 {% endfor %}
convert_token:
 SET LR4 LR6 ; SET LR7 CR0 ; SET LR0 CR0 ;;
 SET LR1 LR5 ;;
 ADDB LRD0 LR9 ;;
convert_group:
 SET LR2 CR0 ; SET LR3 LR5 ;;
 {% for item in range(8) %}
 LD.MULT R0 LR4 {{ cr.stage }} ;;
 MULT.VE LR15 CR1 0 LR15 {{ ds }} {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD0 LRD2 4 ; ADD LR4 LR4 {{ cr.blocks }} ;;
 ADDBI LRD2 4 ;;
 {% endfor %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; INC LR7 1 ; BLT.S LR7 LR8 convert_group ;;
 INC LR9 4 ; INC LR11 1 ;;
 BLT.S LR9 LR10 convert_nowrap ;;
 SET LR9 CR0 ; INC LR6 1 ;;
convert_nowrap:
 BLT.S LR11 LR12 convert_token ;;
 HALT ;;
