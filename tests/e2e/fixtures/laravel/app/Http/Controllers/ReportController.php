<?php

namespace App\Http\Controllers;

use App\Models\Report;

class ReportController extends Controller
{
    public function index(Report $report)
    {
        $totals = $report->totals();

        return view('reports', ['totals' => $totals]);
    }
}
