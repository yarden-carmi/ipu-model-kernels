{% set chunks = (k + 127) // 128 %}
{% if in0_d1 == 1 and out0_d1 == 1 and in0_d2 == k and out0_d2 == n and chunks <= 32 %}
{# Four K rows stay resident while a tile streams its weights through R0. #}
{% macro dot(count, next_weight=true, branch='') %}
{% for j in range(count) %}
 MULT.RC.VV LR{{ [0, 1, 5, 6][j] }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.full }}.L{% if j == 0 %} ; INC LR4 1{% endif %}{% if not loop.last or next_weight %} ; LD.MULT R0 LR3 {{ cr.w }} ; INC LR3 {{ 1 + (chunks - count if loop.last else 0) }}{% endif %}{% if loop.last %}{{ branch }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro tile(label, ds) %}
 LD.MULT R0 LR10 {{ cr.b }} ; INC LR10 1 ; SET LR2 LR13 ;;
 SET LR11 LR3 ;;
 MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% for group in range((chunks + 3) // 4) %}
{% set count = [4, chunks - group * 4] | min %}
{% for j in range(count) %}
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR{{ [0, 1, 5, 6][j] }} ; INC LR2 1 ;;
{% endfor %}
 SET LR4 LR15 ; LD.MULT R0 LR3 {{ cr.w }} ; INC LR3 1 ;;
{% if ds > 1 %}
 SET LR14 CR0 ;;
{% if ds != 2 %}
 INC LR14 {{ ds - 2 }} ;;
{% endif %}
{% if count == 1 %}
 DEC LR14 1 ;;
{% endif %}
{{ label }}_{{ group }}:
 {{ dot(count, true, ' ; BLT.S LR4 LR14 ' ~ label ~ '_' ~ group) }}
{% endif %}
 {{ dot(count, false) }}
{% if not loop.last %}
 INC LR11 4 ;;
 SET LR3 LR11 ;;
{% endif %}
{% endfor %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full if ds == 128 else cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR13 CR0 ;;
 INC LR1 128 ; SET LR15 CR0 ;;
 ADD LR5 LR1 LR1 ;;
 ADD LR6 LR5 LR1 ; SET LR7 CR0 ; SET LR8 {{ cr.batch_count }} ;;
 DEC LR15 1 ; DEC LR7 1 ; DEC LR13 1 ;;
{# Cyclic slot indices are multiples of 128. #}
vector_batch:
 SET LR10 LR15 ; SET LR3 LR15 ; SET LR9 {{ cr.out_rows }} ;;
{% if n >= 128 %}
{% if n % 128 %}
 DEC LR9 1 ;;
{% endif %}
vector_full:
 {{ tile('vector_body', 128) }}
 DEC LR9 1 ; BNE LR9 CR1 vector_full ;;
{% endif %}
{% if n % 128 %}
 {{ tile('vector_tail', n % 128) }}
{% endif %}
 ADD LR13 LR13 {{ cr.batch_stride }} ; DEC LR8 1 ; BNE LR8 CR1 vector_batch ;;
 HALT ;;
{% elif in0_d0 == 1 and in0_d1 in [16, 32] and in0_d2 == 768 and out0_d1 == in0_d1 and k == 768 and n == 2304 %}
{% macro first_dot(last=false) %}
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L ; INC LR2 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
 MULT.RC.VV LR1 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
 MULT.RC.VV LR6 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
 MULT.RC.VV LR9 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L{% if not last %} ; INC LR3 3 ; LD.MULT R0 LR3 {{ cr.in0 }} ; BLT.S LR2 LR14 fast_first{% endif %} ;;
{% endmacro %}
{% macro second_dot(last=false) %}
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L ; INC LR2 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
 MULT.RC.VV LR1 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L{% if not last %} ; INC LR3 5 ; LD.MULT R0 LR3 {{ cr.in0 }} ; BLT.S LR2 LR14 fast_second{% endif %} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
 SET LR15 CR0 ; INC LR1 128 ; DEC LR8 1 ;;
 DEC LR15 1 ;;
 ADD LR6 LR1 LR1 ; SET LR7 LR8 ; SET LR10 LR8 ;;
 ADD LR9 LR6 LR1 ; SET LR11 {{ cr.out_rows }} ; SET LR4 CR0 ;;
 INC LR4 {{ 128 // in0_d1 - 1 }} ;;
fast_row:
 LD.MULT R1 LR10 {{ cr.b }} ; INC LR10 1 ; SET LR12 LR15 ; SET LR14 CR0 ;;
 MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR13 CR0 ; INC LR14 {{ in0_d1 - 2 }} ;;
fast_feature:
 LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ; INC LR8 1 ; SET LR3 LR15 ; SET LR2 LR12 ;;
 LD.MULT.CYCLIC LR8 {{ cr.w }} LR1 ; INC LR8 1 ;;
 LD.MULT.CYCLIC LR8 {{ cr.w }} LR6 ; INC LR8 1 ;;
 LD.MULT.CYCLIC LR8 {{ cr.w }} LR9 ; INC LR8 1 ;;
 LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
fast_first:
 {{ first_dot() }}
 {{ first_dot(true) }}
 LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ; INC LR8 1 ; SET LR3 LR15 ; SET LR2 LR12 ;;
 LD.MULT.CYCLIC LR8 {{ cr.w }} LR1 ; INC LR8 1 ; INC LR3 4 ;;
 LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
fast_second:
 {{ second_dot() }}
 {{ second_dot(true) }}
 INC LR12 {{ in0_d1 }} ; INC LR13 1 ; INC LR14 {{ in0_d1 }} ; BLT.S LR13 LR4 fast_feature ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; DEC LR11 1 ; BNE LR11 CR1 fast_row ;;
 HALT ;;
{% else %}
{# Accumulate each K-lane dot directly into the corresponding output lane. #}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
 DEC LR7 1 ; SET LR8 {{ cr.batch_count }} ; SET LR15 CR0 ;;
 INC LR15 128 ;;
batch:
 SET LR9 {{ cr.out_rows }} ; SET LR10 CR0 ; SET LR11 CR0 ;;
 SET LR12 {{ cr.in0_d1 }} ; SET LR13 LR1 ;;
outrow:
 LD.MULT R0 LR10 {{ cr.b }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR10 1 ; SET LR4 CR0 ;;
 BEQ LR9 CR1 lastrow ;;
 SET LR14 CR0 ;;
 INC LR14 128 ; B lane_start ;;
lastrow:
 SET LR14 {{ cr.last_count }} ;;
lane_start:
 SET LR2 LR13 ; SET LR3 LR11 ; SET LR6 {{ cr.width }} ;;
{% if (k + 127) // 128 <= 32 %}
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% for chunk_id in range((k + 127) // 128) %}
 LD.MULT R0 LR3 {{ cr.w }} ; INC LR2 1 ;;
 MULT.RC.VV {{ 'LR0' if chunk_id % 2 == 0 else 'LR15' }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.full }}.L ; INC LR3 1{% if not loop.last %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} {{ 'LR15' if chunk_id % 2 == 0 else 'LR0' }}{% endif %} ;;
{% endfor %}
{% else %}
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
 LD.MULT R0 LR3 {{ cr.w }} ; DEC LR6 1 ;;
chunk:
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.full }}.L ; INC LR2 1 ; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.w }} ;;
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; DEC LR6 1 ; BNE LR6 CR1 chunk ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.full }}.L ;;
{% endif %}
 ADD LR13 LR13 {{ cr.width }} ; DEC LR12 1 ; INC LR4 1 ; BNE LR12 CR1 next_lane ;;
 SET LR13 LR1 ; SET LR12 {{ cr.in0_d1 }} ; ADD LR11 LR11 {{ cr.width }} ;;
next_lane:
 BNE LR4 LR14 lane_start ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; DEC LR9 1 ; BNE LR9 CR1 outrow ;;
 ADD LR1 LR1 {{ cr.batch_stride }} ; DEC LR8 1 ; BNE LR8 CR1 batch ;;
 HALT ;;
{% endif %}
