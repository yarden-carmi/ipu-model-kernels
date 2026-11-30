{% set q = cr.qf_gamma ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set slots = ['LR0','LR3'] %}
 {% set k = (channels + 127) // 128 %}
 {% set rem = in0_d1 % in0_d2 %}
 {% set delta = in0_d2 - rem %}
 {% set lane_step = in0_d1 // in0_d2 + 1 %}
 {% set back = channels % 128 == 0 and delta <= 255 and (in0_d2 + delta - 1) // delta < 64 and rem > in0_d2 // 2 and lane_step < 128 %}
 {# With a large remainder, advancing through the strided view usually
    moves backward by delta channels and forward by lane_step positions.
    Check the chunk bound at channel borrows, then count the final elements
    individually. In the fast loop a lane spill reloads the corrected row. #}
 {% macro gather_back(counted) %}
 gather_back_{{ counted }}:
 MULT.EE LR5 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; ADD LR8 LR8 LR14 ; DEC LR12 {{ delta }} ; BLT.S LR12 CR0 gather_borrow_{{ counted }} ;;
 ADDBI LRD2 1 ; INC LR5 {{ lane_step }} ; INC LR10 1{% if not counted %} ; LD.MULT R0 LR8 {{ cr.in0 }} ; BLT.S LR5 LR1 gather_back_False{% else %} ; BGE.S LR5 LR1 gather_lane_wrap_{{ counted }}{% endif %} ;;
 {% if counted %}
 gather_count_next:
 BGE.S LR10 LR13 gather_back_done ;;
 LD.MULT R0 LR8 {{ cr.in0 }} ; B gather_back_True ;;
 {% endif %}
 gather_lane_wrap_{{ counted }}:
 DEC LR5 128 ; INC LR8 1 ; B {{ 'gather_count_next' if counted else 'gather_back_load' }} ;;
 gather_borrow_{{ counted }}:
 ADD LR8 LR8 LR15 ; ADD LR12 LR12 {{ cr.packed }}.H ; INC LR5 {{ lane_step - 1 }} ; BGT.S LR5 LR1 gather_borrow_wrap_{{ counted }} ;;
 gather_borrow_next_{{ counted }}:
 ADDBI LRD2 1 ; INC LR10 1 ; B {{ 'gather_count_next' if counted else 'gather_fast_bound' }} ;;
 gather_borrow_wrap_{{ counted }}:
 DEC LR5 128 ; INC LR8 1 ; B gather_borrow_next_{{ counted }} ;;
 {% endmacro %}
 {% macro gather_step(suffix,count=false) %}
 MULT.EE LR5 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.RESHAPE LRD0 LRD2 7 ; ADD LR8 LR8 LR14{% if rem %} ; INC LR12 {{ [255, rem] | min }}{% endif %} ;;
 {% for i in range(2, (rem + 254) // 255) %}INC LR12 {{ [255, rem - 255*i] | min }} ;;{% endfor %}
 ADDBI LRD2 1{% if count %} ; INC LR10 1{% endif %}{% if in0_d1 // in0_d2 %} ; INC LR5 {{ in0_d1 // in0_d2 }}{% endif %} ; BLT.S LR12 {{ cr.packed }}.H gather_col_{{ suffix }} ;;
 {# The branch sees the pre-increment lane. For full chunks LR13 is
    127, so lane < 127 means the increment cannot cross the row. #}
 SUB LR12 LR12 {{ cr.packed }}.H ; SUB LR8 LR8 LR15 ; INC LR5 1{% if channels % 128 == 0 %} ; BLT.S LR5 LR13 gather_lane_{{ suffix }}{% endif %} ;;
gather_col_{{ suffix }}:
 BLT.S LR5 LR1 gather_lane_{{ suffix }} ;;
 DEC LR5 128 ; INC LR8 1 ;;
gather_lane_{{ suffix }}:
 {% endmacro %}
{% macro scalar(op='ADD',imm='CR1',fmt=q) %}
 MULT.VE LR0 {{ imm }} 0 LR0 {{ full }} {{ fmt }} ; ACC.{{ op }}
{% endmacro %}
{% macro mac(slot,op='ADD',src='R0') %}
 MULT.RC.VV {{ slot }} {{ src }} 0 LR0 {{ full }} {{ q }} ; ACC.{{ op }}
{% endmacro %}
{% macro encode(reg,pieces,ds=full) %}
 ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} {{ reg }} ;;
 {% for i in range(pieces-1) %}
 LD.MULT R0 {{ reg }} {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC {{ reg }} 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} {{ reg }} ;;
 {% endfor %}
{% endmacro %}
{% macro average(staged=false) %}
 {% if not staged %}{{ encode('LR0',1) }}{% endif %}
 LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR1 CR0 ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT R0 LR0 {{ cr.tmp }} ;;
 {% for i in range(2) %}
  {% for slot in slots %}
  {% if not (i == 1 and loop.last) %}
  MULT.RC.VE {{ slot }} LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if i == 0 and loop.first %}.FIRST{% endif %}
 {% if i == 0 and loop.first %} ; LD.MULT.CYCLIC LR1 {{ cr.crow }} LR3{% endif %}
  {% if loop.last and i == 0 %} ; LD.MULT R0 LR1 {{ cr.tmp }}{% endif %} ;;
  {% endif %}
 {% endfor %}
 {% endfor %}
{% endmacro %}
{% macro sum_chunk(ds,first=false,advance=false) %}
 LD.MULT R0 LR5 {{ cr.staged }}{% if advance %} ; INC LR5 1{% endif %} ;;
 MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ ds }} ; ADD LR1 LR5 {{ cr.M }} ;;
 LD.MULT R0 LR1 {{ cr.staged }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.SUM LR0 {{ ds }}
{% endmacro %}
{% macro center(ds,advance) %}
 LD.MULT R0 LR5 {{ cr.staged }} ; ADD LR1 LR5 {{ cr.M }} ;;
 {{ scalar('ADD.FIRST',fmt=q) }} ; LD.MULT R0 LR1 {{ cr.staged }} ;;
 {{ scalar('ADD',fmt=q) }} ; SET LR1 LR8 ; LD.MULT R0 LR1 {{ cr.tmp }}{% if advance %} ; INC LR5 1{% endif %} ;;
 {% for i in range(2) %}
 {{ scalar('SUB') }}{% if not loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }}{% else %} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9 ;;
{% endmacro %}
{% macro center_cached(ds,advance,src) %}
 MULT.RC.VE {{ src }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST{% if src == 'LR15' %} ; INC LR9 1{% else %} ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3{% endif %} ;;
 {% for slot in slots %}
  MULT.RC.VE {{ slot }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} LR9 ;;
{% endmacro %}
{% macro variance(first=false,next=false) %}
 {% if k >= 1 %}
 LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ full }} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {% for i in range(2) %}
 MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }}{% if loop.first %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3{% endif %} ;;
 {% endfor %}
 MULT.RC.VS LR3 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR9 1
 {% else %}
 {# Use the leading centered piece for the variance, retaining both pieces for affine. #}
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ full }}{% if next %} ; INC LR9 2 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% endif %}
 {% endif %}
{% endmacro %}
{# Multiply two-piece factors using the fourth cyclic slot for the transient. #}
{% macro affine(ds,advance,prefetch=false,ready=false) %}
 {% if not prefetch %}SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.gamma }} ;;{% elif not ready %}SET LR10 LR11 ;;{% endif %}
 {# Multiply the hardware rsqrt by both weight pieces. #}
 {% for i in range(2) %}
   {{ mac('LR0','ADD.FIRST' if loop.first else 'ADD') }} ;;
   {{ mac('LR4') }}{% if not loop.last %} ; ADD LR10 LR10 {{ cr.packed }}.L ; LD.MULT R0 LR10 {{ cr.gamma }}{% else %} ; SET LR1 LR12 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR15 ;;
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ mac('LR15','ADD.FIRST') }} ; INC LR9 1 ; LD.MULT R1 LR9 {{ cr.tmp }} ;;
 {{ mac('LR15',src='R1') }} ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR15 ;;
 {{ mac('LR15') }} ; SET LR10 LR11 ; INC LR9 1 ; LD.MULT R0 LR10 {{ cr.beta }} ;;
 {% for i in range(2) %}
  {{ scalar() }}{% if not loop.last %} ; ADD LR10 LR10 {{ cr.packed }}.L ; LD.MULT R0 LR10 {{ cr.beta }}{% else %} ; SET LR1 LR14 ; INC LR14 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1{% if advance %} ; INC LR11 1{% else %} ; ADD LR2 LR2 LR13{% endif %}{% endif %}{% if not loop.last %} ;;{% endif %}
 {% endfor %}
 {% endmacro %}

 {# Convert the handed channel-major, row-lane layout to channel-lane rows. #}
 SET LR4 CR0 ; SET LR6 CR0 ; SET LR9 CR0 ;;
 SET LR11 CR0 ;;
 {% if back %}SUB LR14 LR14 LR15 ;;{% endif %}
gather_row:
 SET LR7 {{ cr.packed }}.L ; SET LR8 LR4 ; SET LR5 LR11 ;;
 SET LR12 LR6 ;;
gather_chunk:
 {% if back %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR0 ; SET LR10 CR0 ; SET LR13 CR0 ;;
 INC LR1 {{ 128 - lane_step }} ; INC LR13 {{ 128 - (in0_d2 + delta - 1) // delta }} ; DEC LR12 {{ delta }} ;;
 B gather_back_load ;;
 {{ gather_back(false) }}
 gather_fast_bound:
 BGE.S LR10 LR13 gather_back_tail ;;
 gather_back_load:
 LD.MULT R0 LR8 {{ cr.in0 }} ; B gather_back_False ;;
 gather_back_tail:
 SET LR13 CR0 ;;
 INC LR13 128 ; LD.MULT R0 LR8 {{ cr.in0 }} ; B gather_back_True ;;
 {{ gather_back(true) }}
 gather_back_done:
 INC LR12 {{ delta }} ;;
 {% else %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR0 ; SET LR10 CR0 ; SET LR13 CR0 ;;
 INC LR1 128 ;;
 {% if channels % 128 %}
 BNE LR7 CR1 gather_full_count ;;
 INC LR13 {{ channels % 128 }} ; B gather_count_ready ;;
gather_full_count:
 {% endif %}
 INC LR13 128 ;;
 {% if channels % 128 %}gather_count_ready:
 SET LR0 CR0 ;;
 {% endif %}
  {# The backedge loads the next element. Peel the final element so the
     last chunk never speculatively reads beyond the input. #}
  DEC LR13 1 ; B gather_lane_loop ;;
gather_element:
  {{ gather_step('loop',true) }}
  LD.MULT R0 LR8 {{ cr.in0 }}{% if rem > 255 %} ; INC LR12 {{ [255, rem - 255] | min }}{% endif %} ; BLT.S LR10 LR13 gather_element ;;
   {{ gather_step('last') }}
 {% endif %}
 {% if channels % 128 %}BNE LR7 CR1 gather_store_full ;;
 ACTIVATE.QUANTIZE identity {{ tail }} {{ q }} {{ cr.staged }} LR9 ; B gather_stored ;;
gather_store_full:{% endif %}
 ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.staged }} LR9 ;;
 {% if channels % 128 %}gather_stored:{% endif %}
 LD.MULT R0 LR9 {{ cr.staged }} ; ADD LR13 LR9 {{ cr.M }} ;;
 {% if channels % 128 %}BNE LR7 CR1 gather_res_full ;;
 {{ scalar('SUB',fmt=q) }} ; ACTIVATE.QUANTIZE identity {{ tail }} {{ q }} {{ cr.staged }} LR13 ; B gather_res_done ;;
gather_res_full:{% endif %}
 {{ scalar('SUB',fmt=q) }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.staged }} LR13 ;;
 {% if channels % 128 %}gather_res_done:{% endif %}
 INC LR9 1 ; DEC LR7 1 ; BGT.S LR7 CR1 gather_chunk ;;
 BGE.S LR9 {{ cr.M }} gather_done ;;
 INC LR6 1 ;;
 {% for i in range(((in0_d1 + 127) // 128 + 254) // 255) %}INC LR4 {{ [255, (in0_d1 + 127) // 128 - 255*i] | min }} ;;{% endfor %}
 BLT.S LR6 {{ cr.packed }}.H gather_check_batch ;;
 SET LR6 CR0 ; SUB LR4 LR4 LR15 ; INC LR11 1 ;;
gather_check_batch:
 SET LR1 CR0 ;;
 {% if in0_d1 // in0_d2 %}INC LR1 {{ in0_d1 // in0_d2 }} ;;{% endif %}
 BNE LR11 LR1 gather_row ;;
 SET LR1 CR0 ;;
 {% for i in range((in0_d1 % in0_d2 + 254) // 255) %}INC LR1 {{ [255, in0_d1 % in0_d2 - 255*i] | min }} ;;{% endfor %}
 BNE LR6 LR1 gather_row ;;
 SUB LR4 LR4 LR14 ; SET LR6 CR0 ; SET LR11 CR0{% if not back %} ; B gather_batch_advance{% else %} ; B gather_row{% endif %} ;;
 {% if not back %}
 gather_batch_advance:
 ADD LR4 LR4 LR15 ; B gather_row ;;
 {% endif %}
gather_done:
 SET LR13 {{ cr.packed }}.L ;;
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 INC LR3 128 ; SET LR14 CR0 ; SET LR8 CR0 ;;
 SET LR4 LR3 ; INC LR8 27 ; SET LR7 CR0 ;;
 INC LR4 128 ; INC LR7 32 ; SET LR12 CR0 ;;
 ADD LR15 LR4 LR3 ; INC LR12 9 ;;
row_loop:
 {% if k < 1 %}
 SET LR5 LR2 ; SET LR9 LR7 ; {{ scalar('ADD.FIRST','CR0') }} ; LD.MULT.CYCLIC LR5 {{ cr.staged }} LR4 ;;
 {% for i in range(k) %}
 {% set ds = tail if loop.last else full %}
 MULT.RC.VE {{ 'LR4' if loop.first else 'LR15' }} CR1 0 LR0 {{ ds }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ ds }}{% if not loop.last %} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.staged }} LR15{% else %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0{% endif %} ;;
 {% endfor %}
 {% else %}
 SET LR5 LR2 ; SET LR9 LR7 ; ADD LR6 LR2 {{ cr.packed }}.L ;;
 {{ scalar('ADD.FIRST','CR0') }} ; DEC LR6 1 ;;
 {% if k == 1 %}
 {{ sum_chunk(tail,true) }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0 ;;
 {% else %}
 {{ sum_chunk(full,true) }} ;;
 INC LR5 1 ;;
sum_loop:
 BEQ LR5 LR6 sum_tail ;;
 {{ sum_chunk(full) }} ; INC LR5 1 ; B sum_loop ;;
sum_tail:
 {{ sum_chunk(tail) }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0 ;;
 {% endif %}
 {% endif %}
 {{ average(true) }}
 SET LR1 LR8 ; SET LR5 LR2 ;;
 {% if k < 1 %}
 {{ encode('LR1',2) }}
 DEC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
 {% for i in range(k) %}{{ center_cached(tail if loop.last else full,not loop.last,'LR4' if loop.first else 'LR15') }}{% endfor %}
 {% else %}
 {{ encode('LR1',2) }}
center_loop:
 BEQ LR5 LR6 center_tail ;;
 {{ center(full,true) }}
 INC LR9 1 ; B center_loop ;;
center_tail:
 {{ center(tail,false) }}
 {% endif %}
 SET LR9 LR7 ; SET LR5 LR2 ; {{ scalar('ADD.FIRST','CR0') }} ;;
 {% if k < 1 %}
  {% for i in range(k) %}{{ variance(loop.first,not loop.last) }}{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0{% endif %} ;;{% endfor %}
 {% else %}
 {{ variance(true) }} ; INC LR5 1 ;;
 {% if k > 1 %}
variance_loop:
 {{ variance() }} ; INC LR5 1 ; BLT.S LR5 LR6 variance_loop ;;
 {% endif %}
 {% endif %}
  LD.MULT.CYCLIC LR0 {{ cr.crow }} LR0 ;;
  {{ average(false) }}
 LD.MULT R0 LR0 {{ cr.epsilon }} ; SET LR1 CR0 ;;
   {{ scalar() }} ; INC LR1 8 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
  {# Keep the Newton correction separately so it is not rounded away. #}
  SET LR1 CR0 ;; INC LR1 4 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
  LD.MULT R0 LR1 {{ cr.tmp }} ;;
  {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
  INC LR1 3 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
  DEC LR1 4 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
  {{ mac('LR0','ADD.FIRST') }} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
  {{ mac('LR0') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
  LD.MULT R0 LR1 {{ cr.tmp }} ;;
  {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
  LD.MULT R0 LR1 {{ cr.tmp }} ;;
  {{ mac('LR0','SUB.FIRST') }} ; DEC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
  {{ mac('LR0','SUB') }} ; SET LR10 CR1 ;;
  INC LR10 1 ; LD.MULT R0 LR10 {{ cr.epsilon }} ;;
  {{ scalar('ADD','CR1') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
  LD.MULT R0 LR1 {{ cr.tmp }} ;;
  {{ mac('LR0','ADD.FIRST') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
  LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR15 ; SET LR10 CR1 ;;
  LD.MULT R1 LR10 {{ cr.epsilon }} ;;
  {{ mac('LR15','ADD.FIRST','R1') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ;;
  LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR4 ;;
  INC LR1 2 ;;
  LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ; SET LR11 CR0 ; SET LR9 LR7 ; SET LR5 LR2 ;;
  {% if k < 1 %}
 {% for i in range(k) %}{{ affine(tail if loop.last else full,not loop.last,true,loop.first) }}{% endfor %}
 {% else %}
affine_loop:
 BEQ LR5 LR6 affine_tail ;;
 {{ affine(full,true) }} ;;
 INC LR5 1 ; B affine_loop ;;
affine_tail:
 {{ affine(tail,false) }} ;;
 {% endif %}
 BLT.S LR2 {{ cr.M }} row_loop ;;
 BGE.S LR14 {{ cr.M }} finished ;;
 SUB LR2 LR2 {{ cr.M }} ;;
 ADD LR2 LR2 {{ cr.packed }}.L ; B row_loop ;;
finished:
 HALT ;;
