{% set qi = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set icg = cin // groups %}
{% set ocg = cout // groups %}
{% macro zero_window() %}
 MULT.RC.VE LR0 CR0 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qi }} {{ cr.windows }} LR7 ; INC LR7 1 ;;
 {% for x in range(2) %}
 ACTIVATE.QUANTIZE identity {{ ds }} {{ qi }} {{ cr.windows }} LR7 ; INC LR7 1 ;;
 {% endfor %}
{% endmacro %}
{% macro stage_tap(x) %}
 {% set idx = ['LR1', 'LR2', 'LR3'][x] %}
 {% if x == 2 and in0_d2 == 1 %}
 MULT.RC.VE LR0 CR0 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ;
 {% else %}
 MULT.RC.VE {{ idx }} CR1 0 LR0 {{ ds }} {{ qi }} ;
 {{ 'ACC.STRIDE 64 on off LR0' if stride == 2 else 'ACC.ADD.FIRST' }} ;
 {% endif %}
 ACTIVATE.QUANTIZE identity {{ cr.right if x == 2 else cr.width }}.L {{ qi }} {{ cr.windows }} LR7 ; INC LR7 {{ 2 if x == 1 and stride == 2 and cin == cout and cout == groups else 1 }} {% if x == 2 and stride == 2 %}; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR2 ; INC LR6 {{ in0_d1 }} ; DEC LR8 1 ; BNE LR8 CR1 stage_y {% endif %};;
{% endmacro %}
{% macro digits(index, first=false, bias=false, next_tap=false, preloaded=false) %}
 {% if not preloaded %}LD.MULT R0 LR12 {{ cr.weights }} ; INC LR12 1 ;;{% endif %}
 {% if bias %} MULT.EE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ;
 {% else %} MULT.RC.VV {{ index }} R0 0 LR0 {{ ds }} {{ qi }} ; {% endif %}
 {{ 'ACC.ADD.FIRST' if first else 'ACC.ADD' }} ; LD.MULT R1 LR12 {{ cr.weights }} ; INC LR12 1 ;;
 {% if bias %} MULT.EE LR2 CR1 0 LR0 {{ ds }} {{ qi }} ;
 {% else %} MULT.RC.VV {{ index }} R1 0 LR0 {{ ds }} {{ qi }} ; {% endif %}
 ACC.ADD {% if next_tap %}; LD.MULT.CYCLIC LR11 {{ cr.windows }} LR2 ; INC LR11 1 {% endif %} ;;
{% endmacro %}
 INC LR2 128 ; LD.MULT.CYCLIC LR0 {{ cr.weights }} LR0 ;;
 INC LR4 255 ;;
 INC LR4 1 ;;
 LD.MULT.CYCLIC LR0 {{ cr.weights }} LR4 ;;
 DEC LR14 1 ;;
batch:
 SET LR1 LR2 ; SET LR3 LR2 ; SET LR7 CR0 ;;
 DEC LR1 1 ; INC LR3 1 ; SET LR9 CR0 ;;
 INC LR9 {{ in0_d1 }} ; DEC LR7 1 ;;
stage_channel:
 SET LR6 LR5 ; SET LR8 CR0 ;;
 INC LR8 {{ in0_d3 }} ;;
  {{ zero_window() }}
 {% if stride == 2 %}LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR2 ;;{% endif %}
stage_y:
  {% if stride != 2 %}LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR2 ;;{% endif %}
  {% if not (stride == 2 and cin == cout and cout == groups) %}{{ stage_tap(0) }}{% endif %}
  {% for x in range(1,3) %}{{ stage_tap(x) }}{% endfor %}
  {% if stride != 2 %}DEC LR8 1 ; INC LR6 {{ in0_d1 }} ; BNE LR8 CR1 stage_y ;;{% endif %}
  {{ zero_window() }}
 INC LR5 1 ; DEC LR9 1 ;;
 BNE LR9 CR0 stage_channel ;;
  ADD LR5 LR5 {{ cr.batch_jump }} ; SET LR1 CR0 ; SET LR6 CR1 ;;
  {% if stride == 2 and cin == cout and cout == groups %}SET LR4 LR2 ;; DEC LR4 1 ;;{% endif %}
group:
 SET LR3 CR0 ;;
 INC LR3 {{ ocg }} ;;
channel:
  SET LR7 LR1 ; SET LR8 CR0 ;;
  INC LR8 {{ out0_d3 }} ;;
 {% if cin == cout and cout == groups %}
 DEC LR6 1 ;;
 LD.MULT R0 LR6 {{ cr.weights }} ; INC LR6 1 ;;
 LD.MULT R1 LR6 {{ cr.weights }} ; INC LR6 1 ;;
  INC LR6 1 ;;
  {% if stride == 2 %}
  SET LR10 LR2 ; SET LR11 LR7 ; SET LR12 CR0 ;;
    INC LR11 3 ; SET LR13 LR2 ;;
   {% endif %}
  {% endif %}
  packed_y:
  {% if cin == cout and cout == groups %}
  {% if stride == 1 %}SET LR13 LR6 ;; DEC LR13 2 ;; LD.MULT R0 LR13 {{ cr.weights }} ;;{% endif %}
  {% if stride != 2 %}SET LR10 LR2 ; SET LR11 LR7 ; SET LR12 CR0 ;;
  DEC LR11 1 ; SET LR13 LR2 ;;{% endif %}
   MULT.EE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR11 {{ cr.windows }} LR2 ; {{ 'DEC' if stride == 2 else 'INC' }} LR11 1 {% if stride == 2 %}; SET LR12 CR0 ; SET LR13 LR2 {% endif %} ;;
   {% if stride != 2 %}MULT.EE LR2 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ;;{% endif %}
  {% for tap in range(9) %}
     MULT.RC.VE {{ 'LR4' if stride == 2 and tap % 3 == 0 else 'LR10' }} LR12 0 {{ 'LR15' if stride == 2 and tap % 3 == 0 else 'LR0' }} {{ ds }} {{ qi }} ; ACC.ADD ; INC LR12 1 {% if loop.last and stride == 2 %}; INC LR11 1 {% endif %}{% if tap == 7 and stride == 2 %}; INC LR13 1 ; LD.MULT.CYCLIC LR11 {{ cr.windows }} LR2 ; INC LR11 1{% endif %} ;;
     {% if not (tap == 7 and stride == 2) %}
     MULT.RC.VE {{ 'LR4' if stride == 2 and tap % 3 == 0 else 'LR10' }} LR13 0 {{ 'LR15' if stride == 2 and tap % 3 == 0 else 'LR0' }} {{ ds }} {{ qi }} ; ACC.ADD ; INC LR13 1 {% if not loop.last %}; LD.MULT.CYCLIC LR11 {{ cr.windows }} LR2 ; {{ 'DEC' if stride == 2 and tap % 3 == 0 else 'INC' }} LR11 {{ 3 if stride == 2 and tap % 3 == 2 else 1 }}{% elif stride == 2 %}; DEC LR8 1 ; INC LR14 1 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; BNE LR8 CR1 packed_y{% endif %} ;;
     {% endif %}
  {% endfor %}
  {% if stride == 1 %}
  SET LR11 LR7 ; SET LR12 CR0 ; LD.MULT R0 LR6 {{ cr.weights }} ;;
  DEC LR11 1 ;;
  MULT.EE LR0 CR1 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR11 {{ cr.windows }} LR2 ; INC LR11 1 ;;
  {% for tap in range(9) %}
  MULT.RC.VE LR10 LR12 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR12 1 {% if not loop.last %}; LD.MULT.CYCLIC LR11 {{ cr.windows }} LR2 ; INC LR11 1{% endif %} ;;
  {% endfor %}
  {% endif %}
 {% elif icg == 1 %}
 SET LR12 LR6 ; SET LR10 LR2 ; SET LR11 LR7 ;;
 DEC LR12 1 ; DEC LR11 1 ;;
 LD.MULT R0 LR12 {{ cr.weights }} ; INC LR12 1 ;;
 {{ digits('LR0', first=true, bias=true, preloaded=true) }}
 ADD LR12 LR6 CR1 ; LD.MULT.CYCLIC LR11 {{ cr.windows }} LR2 ; INC LR11 1 ;;
 {% for tap in range(9) %}
 {{ digits('LR10', next_tap=(tap < 8)) }}
 {% endfor %}
 {% else %}
 SET LR12 LR6 ; SET LR9 CR0 ; SET LR10 LR2 ;;
 INC LR9 1 ; DEC LR12 1 ;;
 {{ digits('LR0', first=true, bias=true) }}
member:
 ADD LR12 LR6 CR1 ; SET LR11 LR7 ; SET LR13 CR0 ;;
 DEC LR11 1 ; INC LR13 {{ icg }} ;;
input_channel:
 LD.MULT.CYCLIC LR11 {{ cr.windows }} LR2 ; INC LR11 1 ;;
 {% for tap in range(9) %}
 {{ digits('LR10', next_tap=(tap < 8)) }}
 {% endfor %}
 DEC LR13 1 ; ADD LR11 LR11 {{ cr.next_plane }} ;;
 BNE LR13 CR0 input_channel ;;
 INC LR7 {{ 3 * stride }} ; DEC LR10 {{ out0_d2 }} ; DEC LR9 1 ;;
 BNE LR9 CR0 member ;;
 {% endif %}
 {% if not (cin == cout and cout == groups and stride == 2) %}ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; INC LR14 1 ; DEC LR8 1 {% if icg == 1 %}; INC LR7 {{ 3 * stride }} {% endif %}; BNE LR8 CR1 packed_y ;;{% endif %}
  {% if cin == cout and cout == groups %}DEC LR3 1 {% if stride == 1 %}; INC LR6 1 {% endif %};;{% else %}ADD LR6 LR12 CR1 ; DEC LR3 1 ;;{% endif %}
 BNE LR3 CR0 channel ;;
 ADD LR1 LR1 {{ cr.group_plane }} ; BLT.S LR6 {{ cr.packed_end if cin == cout and cout == groups else cr.weight_rows }} group ;;
 DEC LR15 1 ;;
 BNE LR15 CR0 batch ;;
 HALT ;;
