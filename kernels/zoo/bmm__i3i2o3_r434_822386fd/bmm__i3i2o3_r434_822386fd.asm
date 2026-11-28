{% set k = cr.kconfig ~ '.L' %}
{% set m = cr.mconfig ~ '.L' %}
{% set tiles = cr.mconfig ~ '.H' %}
{% set bs = cr.bconfig ~ '.L' %}
{% set ast = cr.astride ~ '.L' %}
{% set ar = cr.astride ~ '.H' %}
{% macro output(half) -%}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11
{%- endmacro %}
{% macro panel(half,ptr) -%}
 ACTIVATE.QUANTIZE identity {{ cr.ds }}.{{ half }} {{ cr.qf_in1 }}.L {{ cr.panel }} {{ ptr }}
{%- endmacro %}
group:
 SET LR14 {{ cr.in0_d1 }} ; SET LR10 CR0 ; SET LR1 {{ cr.in0_d1 }} ;;
group_offset:
 ADD LR10 LR10 {{ k }} ; DEC LR1 1 ; BNE LR1 CR1 group_offset ;;
head:
 SET LR4 LR13 ; SET LR5 LR10 ; SET LR7 CR0 ;;
 INC LR7 128 ;;
normalize:
 BLT.S LR5 LR7 select ;;
 DEC LR5 128 ; INC LR4 1 ; B normalize ;;
select:
 SET LR1 CR0 ;;
 INC LR1 64 ;;
 BEQ LR1 {{ cr.n }} medium_check ;;
dot_select:
 SET LR0 CR0 ;;
 BLT.S LR7 {{ cr.n }} transpose_select ;;
 BLT.S LR7 {{ k }} transpose_select ;;
 ADD LR8 LR5 {{ k }} ; SET LR2 LR12 ; SET LR9 {{ m }} ;;
 BLT.S LR7 LR8 align ;;
 SET LR8 LR4 ; B dot_setup ;;
align:
 SET LR8 CR0 ; SET LR6 LR4 ; SET LR1 CR0 ;;
 INC LR1 128 ; SET LR3 {{ cr.n }} ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
 DEC LR8 1 ; DEC LR3 1 ; BEQ LR3 CR1 align_last ;;
align_column:
 LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR1 ; ADD LR7 LR6 CR1 ;;
 MULT.RC.VE LR5 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.bconfig }}.H {{ cr.qf_in1 }}.L {{ cr.panel }} LR8 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ; ADD LR6 LR6 {{ bs }} ; INC LR8 1 ; DEC LR3 1 ; BNE LR3 CR1 align_column ;;
align_last:
 LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR1 ; ADD LR7 LR6 CR1 ;;
 MULT.RC.VE LR5 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.bconfig }}.H {{ cr.qf_in1 }}.L {{ cr.panel }} LR8 ; ADD LR6 LR6 {{ bs }} ; INC LR8 1 ;;
 SET LR5 CR0 ; SET LR8 CR0 ; SUB LR4 LR6 LR4 ; B aligned_setup ;;
{% macro dot(tag, base, stride) %}
{{ tag }}_setup:
 SET LR3 {{ cr.n }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR11 1 ;;
 DEC LR3 1 ; DEC LR9 1 ;;
 SET LR1 LR3 ; BEQ LR9 CR0 {{ tag }}f_row ;;
 {% macro dots(label, prefetch) %}
{{ label }}_row:
 LD.MULT.CYCLIC LR8 {{ base }} LR0 ; SET LR6 LR8 ; SUB LR7 LR0 CR1 ; INC LR11 1 ; BEQ LR3 CR0 {{ label }}_last ;;
{{ label }}_column:
 MULT.RC.VV LR5 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR7 {{ cr.bconfig }}.H ; LD.MULT.CYCLIC LR6 {{ base }} LR0 ; ADD LR6 LR6 {{ stride }} ; INC LR7 1 ; DEC LR1 1 ; BNE LR1 CR1 {{ label }}_column ;;
{{ label }}_last:
 MULT.RC.VV LR5 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR3 {{ cr.bconfig }}.H ; {{ output('H') }} ; {% if prefetch %}LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ ast }} ; SET LR1 LR3 ; DEC LR9 1 ; BNE LR9 CR1 {{ label }}_row ;{% endif %} ;;
 {% endmacro %}
 {{ dots(tag,true) }}
 {{ dots(tag~'f',false) }}
{% if tag == 'aligned' %}
 SET LR6 LR4 ;;
{% else %}
 SUB LR6 LR6 LR4 ;;
 ADD LR6 LR6 {{ bs }} ;;
{% endif %}
 INC LR11 1 ; DEC LR14 1 ;;
 BNE LR14 CR0 head_done ;;
 ADD LR13 LR13 LR6 ; B head_done ;;
{% endmacro %}
{{ dot('dot', cr.in1, bs) }}
{{ dot('aligned', cr.panel, 'CR1') }}
head_done:
 BEQ LR14 CR0 group_done ;;
 ADD LR12 LR12 {{ ar }} ; ADD LR10 LR10 {{ k }} ; B head ;;
group_done:
 ADD LR12 LR2 {{ ar }} ; DEC LR15 1 ;;
 BNE LR15 CR0 group ;;
 HALT ;;

transpose_select:
 SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 INC LR1 128 ; INC LR2 36 ; INC LR3 4 ;;
 ADD LR1 LR1 LR1 ;;
 BNE LR1 {{ cr.n }} generic_transpose ;;
 BNE LR2 {{ k }} generic_transpose ;;
 BNE LR3 {{ cr.in0_d1 }} generic_transpose ;;
 BNE LR3 {{ bs }} generic_transpose ;;
 BNE LR14 {{ cr.in0_d1 }} radix_head ;;
 B radix_panel ;;

medium_check:
 SET LR1 CR0 ; SET LR6 LR5 ;;
 INC LR1 48 ; INC LR6 48 ;;
 BEQ LR1 {{ k }} shuffle_panel ;;
 B dot_select ;;

{# Each stride pass trades lane bits for column bits. Scratch rows 0..47
   are the final panel; the four intermediate planes use 32 rows each. #}
shuffle_panel:
 SET LR0 CR0 ; SET LR1 CR1 ; SET LR2 CR1 ;;
 INC LR2 1 ; SET LR3 CR1 ; SET LR10 CR0 ;;
 INC LR3 2 ; BLT.S LR7 LR6 shuffle_cross ;;
{% macro shuffle_first(mode, parity, cross) %}
 SET LR6 LR4 ; SET LR7 CR0 ; SET LR8 CR0 ;;
 INC LR7 {{46+parity}} ; INC LR8 14 ; LD.MULT R0 LR6 {{ cr.in1 }} ;;
 {% for tail in [false,true] %}
 {% if not tail %} shuffle_first_{{parity}}_{{cross}}: {% endif %}
 {% for j in range(4) %}
 {% if cross %} ADD LR9 LR6 CR1 ; LD.MULT R1 LR9 {{ cr.in1 }} ;; {% endif %}
 MULT.VE LR5 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.STRIDE 64 {{mode}} on LR{{j}} ; ADD LR6 LR6 {{bs}} ; {% if not tail or not loop.last %} LD.MULT R0 LR6 {{ cr.in1 }} ; {% endif %} {% if loop.last %} INC LR7 2 ; {{panel('L','LR7')}} ; {% if not tail %} DEC LR8 1 ; BNE LR8 CR0 shuffle_first_{{parity}}_{{cross}} ; {% endif %} {% endif %} ;;
 {% endfor %}
 {% endfor %}
{% endmacro %}
{{ shuffle_first('on',0,false) }}
{{ shuffle_first('on_inv',1,false) }}
 B shuffle_second ;;
shuffle_cross:
{{ shuffle_first('on',0,true) }}
{{ shuffle_first('on_inv',1,true) }}
shuffle_second:
 BNE LR14 CR1 shuffle_s2_start ;;
 SUB LR6 LR6 LR4 ;;
 ADD LR13 LR13 LR6 ;;
shuffle_s2_start:
{% for mode in range(4) %}
 SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
 INC LR6 48 ; INC LR7 {{73+2*mode}} ; INC LR8 3 ; LD.MULT R0 LR6 {{cr.panel}} ;;
shuffle_s2_{{mode}}:
 {% for p in range(2) %}
 {% for j in range(4) %}
 MULT.VE LR0 CR1 0 LR0 {{cr.ds}}.L {{cr.qf_in1}}.L ; ACC.STRIDE 16 {{'on_inv' if mode%2 else 'on'}} {{'on_inv' if mode>=2 else 'on'}} LR{{j}} ;
 {% if not loop.last %} INC LR6 2 ; {% elif p == 0 %} DEC LR6 5 ; INC LR7 7 ; {{panel('L','LR7')}} ; {% else %} INC LR6 1 ; INC LR7 1 ; {{panel('L','LR7')}} ; DEC LR8 1 ; BNE LR8 CR0 shuffle_s2_{{mode}} ; {% endif %}
 LD.MULT R0 LR6 {{cr.panel}} ;;
 {% endfor %}
 {% endfor %}
{% endfor %}
{# S2 output pairs are adjacent; its destination cursor advances by eight
   after each pair (the first store above starts at the pair's first row). #}
{% macro shuffle_merge(stage,mode,group,src,gap,dest) %}
 SET LR6 CR0 ; SET LR7 CR0 ; SET LR9 CR0 ;;
 INC LR6 {{src}} ; INC LR7 {{dest-1}} ; SET LR8 CR0 ; LD.MULT R0 LR6 {{cr.panel}} ;;
 INC LR9 {{src+gap-1}} ; INC LR8 {{group-1}} ;;
shuffle_merge_{{stage}}:
 MULT.VE LR0 CR1 0 LR0 {{cr.ds}}.L {{cr.qf_in1}}.L ; ACC.STRIDE 16 {{mode}} off LR0 ; LD.MULT R0 LR9 {{cr.panel}} ; INC LR9 1 ;;
 MULT.VE LR0 CR1 0 LR0 {{cr.ds}}.L {{cr.qf_in1}}.L ; ACC.STRIDE 16 {{mode}} off LR2 ; INC LR6 1 ; LD.MULT R0 LR6 {{cr.panel}} ; INC LR7 1 ; {{panel('L','LR7')}} ; DEC LR8 1 ; BNE LR8 CR0 shuffle_merge_{{stage}} ;;
{% endmacro %}
{# Keep k5 next to the previously extracted bits until the final unpack. #}
{% for c in range(2) %}
 {{shuffle_merge('s3_'~c~'_0','on',8,80+c*16,8,112+c*16)}}
 {{shuffle_merge('s3_'~c~'_1','on_inv',8,80+c*16,8,120+c*16)}}
{% endfor %}
{{shuffle_merge('s4_0','on',16,112,16,144)}}
{{shuffle_merge('s4_1','on_inv',16,112,16,160)}}
{# Rows are ordered [k3,k2,k5,k1,k0], lanes [column,k4]. #}
 SET LR6 CR0 ; SET LR4 CR0 ;;
 INC LR6 144 ; DEC LR4 1 ;;
{% for g in range(8) %}
 {% set high = g%2 %}
 {% set idx = (g//2)*4 %}
 SET LR8 LR4 ; SET LR9 CR0 ; SET LR5 LR4 ; LD.MULT R0 LR6 {{cr.panel}} ;;
 INC LR8 {{(32 if high else 0)+idx}} ; INC LR9 3 ; INC LR5 {{16+idx}} ;;
shuffle_unpack_{{g}}:
 MULT.VE LR0 CR1 0 LR0 {{cr.ds}}.L {{cr.qf_in1}}.L ; ACC.STRIDE 16 on off LR0 ; {{ panel('H','LR8') }} ; INC LR8 1 ; {% if high %} INC LR6 1 ; LD.MULT R0 LR6 {{cr.panel}} ; DEC LR9 1 ; BNE LR9 CR0 shuffle_unpack_{{g}} ; {% endif %} ;;
 {% if not high %}
 MULT.VE LR0 CR1 0 LR0 {{cr.ds}}.L {{cr.qf_in1}}.L ; ACC.STRIDE 16 on_inv off LR0 ; {{panel('H','LR5')}} ; INC LR6 1 ; LD.MULT R0 LR6 {{cr.panel}} ; INC LR5 1 ; DEC LR9 1 ; BNE LR9 CR0 shuffle_unpack_{{g}} ;;
 {% endif %}
{% endfor %}
 B block_compute ;;

{# Swap one lane bit for one column bit per pass. Process all four heads
   together; high K bits go first so unused K bands drop out early. #}
{% macro radix_pass(tag, src, dst, count, width, h, v, raw=false) %}
 {% set base = cr.in1 if raw else cr.panel %}
 {% set step = 4 if raw else 1 %}
 SET LR2 {{ 'LR8' if raw else 'CR0' }} ; SET LR3 CR0 ; SET LR6 CR0 ;;
 {% for i in range([ (dst-1)//255, src//255 ]|max) %}
 {% if i < (dst-1)//255 %} INC LR3 255 ; {% endif %} {% if i < src//255 %} INC LR2 255 ; {% endif %} ;;
 {% endfor %}
 INC LR2 {{src%255}} ; INC LR3 {{(dst-1)%255}} ; INC LR6 {{count-1}} ; LD.MULT R0 LR2 {{base}} ;;
 {{tag}}:
 MULT.VE LR0 CR1 0 LR0 {{cr.ds}}.L {{cr.qf_in1}}.L ; ACC.STRIDE {{width}} {{h}} {{v}} LR0 ; INC LR2 {{step}} ; LD.MULT R0 LR2 {{base}} ; BEQ LR6 CR0 {{tag}}_last ;;
 MULT.VE LR0 CR1 0 LR0 {{cr.ds}}.L {{cr.qf_in1}}.L ; ACC.STRIDE {{width}} {{h}} {{v}} LR1 ; INC LR2 {{step}} ; INC LR3 1 ; DEC LR6 1 ; LD.MULT R0 LR2 {{base}} ; {{panel('L','LR3')}} ; B {{tag}} ;;
 {{tag}}_last:
 MULT.VE LR0 CR1 0 LR0 {{cr.ds}}.L {{cr.qf_in1}}.L ; ACC.STRIDE {{width}} {{h}} {{v}} LR1 ; INC LR3 1 ; {{panel('L','LR3')}} ;;
{% endmacro %}

radix_panel:
 SET LR0 CR0 ; SET LR1 CR1 ; SET LR10 CR0 ;;
 INC LR1 1 ; SET LR8 LR13 ;;
radix_tile:
 {{radix_pass('radix_60',1,288,64,64,'off','on',true)}}
 {{radix_pass('radix_61',1,352,64,64,'off','on_inv',true)}}
 {{radix_pass('radix_tail',2,416,64,64,'off','on',true)}}
 {{radix_pass('radix_50',288,544,96,32,'off','on')}}
 {{radix_pass('radix_51',288,640,64,32,'off','on_inv')}}
 {{radix_pass('radix_40',576,288,64,16,'off','on')}}
 {{radix_pass('radix_41',544,352,80,16,'off','on_inv')}}
 {% for i in range(3) %}
 {% set count = 72 %}
 {% set src = 288 if i%2==0 else 544 %}
 {% set dst = 544 if i%2==0 else 288 %}
 {{radix_pass('radix_h'~i~'_0',src,dst,count,16,'on','off')}}
 {{radix_pass('radix_h'~i~'_1',src,dst+count,count,16,'on_inv','off')}}
 {% endfor %}

 {# Nine surviving 16-K bands; their first K slots (relative to the view)
    are 48,112,16,80,0,64,128,32,96. Restore natural K on the final stores. #}
 SET LR2 CR0 ; SET LR4 LR10 ; SET LR5 CR0 ;;
 INC LR2 200 ; INC LR5 8 ; SET LR7 CR0 ;;
 INC LR2 200 ;;
 INC LR2 144 ; LD.MULT R0 LR2 {{cr.panel}} ;;
 INC LR7 128 ;;
radix_unpack:
 SET LR3 LR4 ;;
 {% set bands = [48,112,16,80,0,64,128,32,96] %}
 {% for band in bands %}
 {% set delta = 2*band if loop.first else 2*(band-bands[loop.index0-1])-16 %}
 MULT.VE LR0 CR1 0 LR0 {{cr.ds}}.L {{cr.qf_in1}}.L ; ACC.STRIDE 16 on off LR0 ; INC LR2 1 ; LD.MULT R1 LR2 {{cr.panel}} ; {% if delta < -127 %} DEC LR3 112 ; {% endif %} ;;
 MULT.VE LR7 CR1 0 LR0 {{cr.ds}}.L {{cr.qf_in1}}.L ; ACC.STRIDE 16 on off LR1 ; {{ 'INC' if delta>=0 else 'DEC' }} LR3 {{ (delta+112 if delta < -127 else delta)|abs }} ; {{panel('L','LR3')}} ;;
 MULT.VE LR0 CR1 0 LR0 {{cr.ds}}.L {{cr.qf_in1}}.L ; ACC.STRIDE 16 on_inv off LR0 ; INC LR2 1 ; LD.MULT R0 LR2 {{cr.panel}} ;;
 MULT.VE LR7 CR1 0 LR0 {{cr.ds}}.L {{cr.qf_in1}}.L ; ACC.STRIDE 16 on_inv off LR1 ; INC LR3 16 ; {{panel('L','LR3')}} ; {% if loop.last %} INC LR4 2 ; DEC LR5 1 ; BNE LR5 CR1 radix_unpack ; {% endif %} ;;
 {% endfor %}
 INC LR8 128 ; INC LR10 1 ;;
 INC LR8 128 ;;
 INC LR8 128 ;;
 INC LR8 128 ; BEQ LR10 CR1 radix_tile ;;
 SET LR13 LR8 ;;
radix_head:
 SET LR6 {{cr.in0_d1}} ; SET LR1 CR0 ;;
 SUB LR6 LR6 LR14 ;;
 BEQ LR6 CR0 radix_compute ;;
radix_head_offset:
 INC LR1 72 ; DEC LR6 1 ; BNE LR6 CR1 radix_head_offset ;;
radix_compute:
 SET LR10 CR0 ; DEC LR14 1 ; SET LR4 CR0 ;;
 SET LR5 CR0 ; INC LR4 128 ;;
 INC LR5 128 ; B block_compute_ready ;;

block_compute:
 DEC LR14 1 ; SET LR4 CR0 ; SET LR5 CR0 ;;
 INC LR4 128 ; INC LR5 128 ; SET LR1 CR0 ;;
 INC LR5 128 ; SET LR2 LR12 ; SET LR3 {{ m }} ; LD.MULT.CYCLIC LR1 {{ cr.panel }} LR4 ;;
 INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.panel }} LR5 ; DEC LR3 1 ;;
 LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR11 1 ; BEQ LR3 CR0 medium_final_row ;;
 {% macro medium_row(tag, prefetch) %}
 {{tag}}_row:
 MULT.RC.VE LR4 LR10 0 LR10 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR8 LR1 ; SET LR6 CR0 ; INC LR11 1 ;;
 MULT.RC.VE LR5 LR6 0 LR10 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.panel }} LR10 ; INC LR8 1 ; INC LR6 1 ;;
 {{tag}}_reduce:
 MULT.RC.VE LR10 LR6 0 LR10 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.panel }} LR10 ; INC LR8 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.kconfig }}.H {{tag}}_reduce ;;
 MULT.RC.VE LR10 LR6 0 LR10 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ; {{ output('H') }} ; {% if prefetch %} LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ ast }} ; DEC LR3 1 ; BNE LR3 CR1 {{tag}}_row ; {% endif %} ;;
 {% endmacro %}
 {{ medium_row('medium',true) }}
 {{ medium_row('medium_final',false) }}
 {# Restore the common tail's next-output and final-query pointers. #}
 B medium_compute_done ;;
block_compute_ready:
 INC LR5 128 ; SET LR9 LR11 ; SET LR7 {{ tiles }} ;;

wide_tile:
 SET LR2 LR12 ; SET LR3 {{ m }} ; SUB LR11 LR9 {{ tiles }} ;;
 LD.MULT.CYCLIC LR1 {{ cr.panel }} LR4 ; SET LR8 LR1 ; DEC LR3 1 ;;
 LD.MULT.CYCLIC LR8 {{ cr.panel }} LR5 ; ADD LR8 LR8 {{ tiles }} ;;
 LD.MULT R0 LR2 {{ cr.in0 }} ; BEQ LR3 CR0 wide_final_row ;;
{% macro wide_row(tag, prefetch) %}
{{ tag }}_row:
 MULT.RC.VE LR4 LR10 0 LR10 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR8 LR1 {{ tiles }} ; SET LR6 CR0 ; ADD LR11 LR11 {{ tiles }} ;;
 MULT.RC.VE LR5 LR6 0 LR10 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.panel }} LR10 ; ADD LR8 LR8 {{ tiles }} ; INC LR6 1 ;;
{{ tag }}_reduce:
 MULT.RC.VE LR10 LR6 0 LR10 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.panel }} LR10 ; ADD LR8 LR8 {{ tiles }} ; INC LR6 1 ; BLT.S LR6 {{ cr.kconfig }}.H {{ tag }}_reduce ;;
 MULT.RC.VE LR10 LR6 0 LR10 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ output('H') }} ; INC LR6 1 ; {% if prefetch %}ADD LR2 LR2 {{ ast }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR3 1 ; BNE LR3 CR1 {{ tag }}_row ;{% endif %} ;;
{% endmacro %}
{# Count rows after this one so the penultimate drain can prefetch the last. #}
{{ wide_row('wide',true) }}
{{ wide_row('wide_final',false) }}
 INC LR9 1 ; INC LR1 1 ; DEC LR7 1 ;;
 BNE LR7 CR0 wide_tile ;;
medium_compute_done:
 INC LR11 1 ; SET LR7 {{ cr.in0_d1 }} ; BEQ LR14 CR0 group_done ;;
 ADD LR7 LR7 {{ cr.in0_d1 }} ;;
 SUB LR7 LR7 LR14 ;;
restore_head_offset:
 ADD LR10 LR10 {{ k }} ; DEC LR7 1 ; BNE LR7 CR1 restore_head_offset ;;
 ADD LR12 LR12 {{ ar }} ; B head ;;

{# General transpose for tails and reductions spanning multiple A rows. #}
generic_transpose:
 SET LR7 CR0 ; SET LR0 CR0 ;;
generic_k:
 SET LR6 LR4 ; SET LR8 LR7 ; SET LR9 {{ cr.n }} ;;
generic_panel_tile:
 SET LR3 CR0 ; SET LR1 CR0 ; LD.MULT R0 LR6 {{ cr.in1 }} ;;
 MULT.EE LR5 CR0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; INC LR1 128 ;;
 BLT.S LR1 LR9 generic_width ;;
 SET LR1 LR9 ;;
generic_width:
 DEC LR1 1 ;;
 BEQ LR1 CR0 generic_drain ;;
 MULT.EE LR5 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; LD.MULT R0 LR6 {{ cr.in1 }} ; ADD LR6 LR6 {{ bs }} ; DEC LR1 1 ; BEQ LR1 CR1 generic_advance ;;
generic_gather:
 MULT.EE LR5 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; LD.MULT R0 LR6 {{ cr.in1 }} ; ADD LR6 LR6 {{ bs }} ; ADDBI LRD2 1 ; DEC LR1 1 ; BNE LR1 CR1 generic_gather ;;
generic_advance:
 ADDBI LRD2 1 ;;
generic_drain:
 MULT.EE LR5 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ; ADD LR6 LR6 {{ bs }} ;;
 SET LR1 CR0 ;;
 INC LR1 128 ;;
 BLT.S LR1 LR9 generic_full ;;
 {{ panel('H','LR8') }} ; INC LR7 1 ; INC LR5 1 ;;
 BGE.S LR7 {{ k }} generic_panel_done ;;
 INC.MODP2 LR5 CR0 7 ;;
 BNE LR5 CR0 generic_k ;;
 INC LR4 1 ; B generic_k ;;
generic_full:
 {{ panel('L','LR8') }} ;;
 DEC LR9 128 ; ADD LR8 LR8 {{ k }} ; B generic_panel_tile ;;
generic_panel_done:
 SUB LR6 LR6 LR4 ; DEC LR14 1 ;;
 BNE LR14 CR0 generic_multiply ;;
 ADD LR13 LR13 LR6 ;;
generic_multiply:
 SET LR9 {{ m }} ; SET LR2 LR12 ; SET LR3 CR0 ;;
 INC LR3 128 ;;
generic_row:
 SET LR8 CR0 ; SET LR4 {{ cr.n }} ;;
generic_tile:
 SET LR5 LR2 ; SET LR7 {{ k }} ;;
 MULT.VE LR0 CR0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
generic_chunk:
 LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR6 CR0 ; SET LR1 LR7 ;;
 INC LR5 1 ; DEC LR6 1 ;;
 BLE.S LR1 LR3 generic_count ;;
 SET LR1 LR3 ;;
generic_count:
 SUB LR7 LR7 LR1 ;;
 LD.MULT.CYCLIC LR8 {{ cr.panel }} LR0 ; DEC LR1 1 ;;
 BEQ LR1 CR0 generic_last ;;
generic_reduce:
 MULT.RC.VE LR0 LR6 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.panel }} LR0 ; INC LR8 1 ; INC LR6 1 ; DEC LR1 1 ; BNE LR1 CR1 generic_reduce ;;
generic_last:
 MULT.RC.VE LR0 LR6 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ; INC LR6 1 ; BNE LR7 CR0 generic_chunk ;;
 BLT.S LR3 LR4 generic_store_full ;;
 {{ output('H') }} ; DEC LR9 1 ; BEQ LR9 CR1 generic_done ;;
 INC LR11 1 ; ADD LR2 LR2 {{ ast }} ; B generic_row ;;
generic_done:
 INC LR11 1 ; B head_done ;;
generic_store_full:
 {{ output('L') }} ; DEC LR4 128 ;;
 INC LR11 1 ; B generic_tile ;;
